'use strict'
const { spawn } = require('node:child_process')
const { createHash, randomBytes } = require('node:crypto')
const { createReadStream, createWriteStream } = require('node:fs')
const fs = require('node:fs/promises')
const net = require('node:net')
const { availableParallelism } = require('node:os')
const path = require('node:path')
const { Readable, Transform } = require('node:stream')
const { pipeline } = require('node:stream/promises')
const { setTimeout: delay } = require('node:timers/promises')

const revision = 'f6d5376be1edb4d416d56da11e5397a961aca8ae'
const repositoryId = '69a2f5f8ef408247323ee8f4'
const digest = 'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223'
const hub = 'https://huggingface.co'

async function sha256(file) {
  const hash = createHash('sha256')
  for await (const chunk of createReadStream(file)) hash.update(chunk)
  return hash.digest('hex')
}

async function downloadModel(target, progress, signal) {
  async function request(url) {
    const response = await fetch(url, { signal })
    if (!response.ok) throw Error('The model download returned HTTP ' + response.status + '.')
    return response
  }
  const models = await (await request(hub + '/api/models?author=unsloth&search=2B-GGUF&limit=1000')).json()
  const repo = models.find(model => model._id === repositoryId)?.id
  if (!/^unsloth\/[A-Za-z0-9_.-]+$/.test(repo ?? '')) throw Error('The pinned model could not be found.')
  const manifest = await (await request(hub + '/api/models/' + repo + '/revision/' + revision)).json()
  const files = manifest.siblings.filter(file => file.rfilename.endsWith('-Q4_K_M.gguf'))
  if (manifest.sha !== revision || files.length !== 1) throw Error('The model catalog did not match the pinned version.')
  const response = await request(hub + '/' + repo + '/resolve/' + revision + '/' + encodeURIComponent(files[0].rfilename))
  const total = Number(response.headers.get('content-length'))
  let received = 0
  let last = 0
  const limit = 2_000_000_000
  const meter = new Transform({
    transform(chunk, _, done) {
      received += chunk.length
      if (received > limit) return done(Error('The model download is larger than expected.'))
      if (received - last >= 8_000_000) {
        last = received
        progress(total > 0 ? 'Downloading model… ' + Math.min(100, Math.floor(100 * received / total)) + '%' : 'Downloading model… ' + Math.floor(received / 1_000_000) + ' MB')
      }
      done(null, chunk)
    }
  })
  const temp = target + '.partial'
  try {
    await pipeline(Readable.fromWeb(response.body), meter, createWriteStream(temp), { signal })
    progress('Verifying model…')
    if (await sha256(temp) !== digest) throw Error('The model checksum did not match. Try the download again.')
    await fs.rename(temp, target)
  } finally {
    await fs.rm(temp, { force: true })
  }
}

async function openPort() {
  return new Promise((resolve, reject) => {
    const listener = net.createServer()
    listener.once('error', reject)
    listener.listen(0, '127.0.0.1', () => {
      const { port } = listener.address()
      listener.close(error => error ? reject(error) : resolve(port))
    })
  })
}

class LocalModel {
  constructor(exe, modelFile) {
    this.exe = exe
    this.modelFile = modelFile
  }

  async start(signal) {
    if (await sha256(this.modelFile) !== digest) throw Error('Model file failed verification. Download it again.')
    signal.throwIfAborted()
    const port = await openPort()
    signal.throwIfAborted()
    this.url = 'http://127.0.0.1:' + port
    this.headers = { authorization: 'Bearer ' + randomBytes(32).toString('hex'), 'content-type': 'application/json' }
    const env = Object.fromEntries(Object.entries(process.env).filter(([name]) => !name.toUpperCase().startsWith('LLAMA_')))
    env.LLAMA_API_KEY = this.headers.authorization.slice(7)
    const server = spawn(this.exe, [
      '-m', this.modelFile, '-c', '7168', '-np', '1', '-t', String(Math.min(8, availableParallelism())), '--alias', 'saryu', '--host', '127.0.0.1',
      '--port', String(port), '--no-webui', '--reasoning', 'off'
    ], { cwd: path.dirname(this.exe), env, windowsHide: true, stdio: 'ignore' })
    this.server = server
    let dead = false
    server.on('error', () => { dead = true })
    server.on('exit', () => { dead = true })
    try {
      for (let i = 0; i < 240 && !dead; i += 1) {
        signal.throwIfAborted()
        if (await this.ready(signal) && !dead) return
        await delay(500, undefined, { signal })
      }
      throw Error('The local model engine could not start. Check available memory and restart Saryu.')
    } catch (error) {
      this.close()
      throw error
    }
  }

  async ready(signal) {
    try {
      const timeout = AbortSignal.any([signal, AbortSignal.timeout(1200)])
      // A ready server must recognise both the private key and the model alias.
      const admitted = await fetch(this.url + '/v1/models', { headers: this.headers, signal: timeout })
      if (!admitted.ok || !(await admitted.json()).data.some(model => model.id === 'saryu')) return false
      const denied = await fetch(this.url + '/tokenize', { method: 'POST', signal: timeout })
      return denied.status === 401
    } catch {
      return false
    }
  }

  close() {
    this.server?.kill()
    this.server = null
  }

  async complete(messages, signal, onToken) {
    if (!this.server || this.server.exitCode !== null) throw Error('Model engine is unavailable.')
    const response = await fetch(this.url + '/v1/chat/completions', {
      method: 'POST', headers: this.headers,
      body: JSON.stringify({model: 'saryu', messages, stream: true, temperature: 0.4, max_tokens: 3072}),
      signal: AbortSignal.any([signal, AbortSignal.timeout(240_000)])
    })
    if (!response.ok || !response.body) throw Error('Model generation failed.')
    let buffer = ''
    let result = ''
    let final = false
    let length = false
    for await (const chunk of response.body.pipeThrough(new TextDecoderStream())) {
      buffer += chunk
      let boundary
      while ((boundary = buffer.indexOf('\n')) !== -1) {
        const line = buffer.slice(0, boundary).trim()
        buffer = buffer.slice(boundary + 1)
        if (!line.startsWith('data:')) continue
        const data = line.slice(5).trim()
        if (data === '[DONE]') { final = true; continue }
        const part = JSON.parse(data).choices?.[0]
        const token = part?.delta?.content
        if (token) { result += token; onToken?.(token) }
        if (part?.finish_reason === 'length') length = true
      }
    }
    if (!final || !result.trim()) throw Error('The model did not finish its response.')
    return { text: result, length }
  }
}

module.exports = { LocalModel, downloadModel, sha256, digest }
