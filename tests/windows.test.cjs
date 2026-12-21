'use strict'
const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs/promises')
const http = require('node:http')
const os = require('node:os')
const path = require('node:path')
const orbit = require('../windows/orbit.cjs')
const {LocalModel} = require('../windows/model.cjs')

test('Windows Orbit recognises app, control, web and project requests', () => {
  assert.deepEqual(orbit.parse('Calculator kholo'), {kind: 'open', value: 'Calculator'})
  assert.deepEqual(orbit.parse('Show controls in Calculator'), {kind: 'controls', app: 'Calculator'})
  assert.deepEqual(orbit.parse('In Calculator click Seven'), {kind: 'controls', app: 'Calculator', label: 'Seven'})
  assert.deepEqual(orbit.parse('YouTube pe science search karo'), {kind: 'search', value: 'science', youtube: true})
  assert.deepEqual(orbit.parse('VS Code me Python calculator banao'), {kind: 'project', value: 'Python calculator banao'})
  assert.deepEqual(orbit.parse('Open VS Code and build an HTML game'), {kind: 'project', value: 'build an HTML game'})
  assert.deepEqual(orbit.parse('In VS Code, write a calculator'), {kind: 'project', value: 'write a calculator'})
  assert.deepEqual(orbit.parse('Ask Saryu what is gravity?'), {kind: 'draft', value: 'what is gravity?'})
  assert.deepEqual(orbit.parse('Hey Orbit, open Calculator'), {kind: 'open', value: 'Calculator'})
  assert.deepEqual(orbit.parse('Okay Orbit, launch Spotify please'), {kind: 'open', value: 'Spotify'})
  assert.deepEqual(orbit.parse('कृपया सेटिंग्स खोलो'), {kind: 'workspace', value: 'Settings'})
  assert.deepEqual(orbit.parse('Code mode kholo'), {kind: 'workspace', value: 'Code'})
  assert.equal(orbit.isConfirm('Hey Orbit, yes please'), true)
  assert.equal(orbit.isConfirm('Haan'), true)
  assert.equal(orbit.isCancel('Ruk jao'), true)
  assert.equal(orbit.isCancel('open Calculator'), false)
  assert.equal(orbit.parse('run an arbitrary shell command'), null)
})

test('Orbit checks inline code and preserves existing projects and files', async () => {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'saryu-tests-'))
  try {
    const project = orbit.projectSpec('Write a guessing game in HTML')
    assert.equal(project.file, 'index.html')
    const a = await orbit.saveProject(root, project, '<h1>First</h1>')
    const b = await orbit.saveProject(root, project, '<h1>Second</h1>')
    const c = await orbit.saveProject(a.folder, project, '<h1>Third</h1>', true)
    assert.notEqual(a.folder, b.folder)
    assert.notEqual(a.file, c.file)
    assert.equal(await fs.readFile(a.file, 'utf8'), '<h1>First</h1>\n')
    assert.match(orbit.checkWeb('<script>let x = </script>', 'html'), /Unexpected/)
    assert.match(orbit.checkWeb('<script>let x = 1', 'html'), /Unclosed/)
    assert.equal(orbit.checkWeb('<h1>Hello</h1><script>let x = 1</script>', 'html'), '')
  } finally {
    await fs.rm(root, {recursive: true, force: true})
  }
})

test('local inference handles split server events and partial failures', async () => {
  const server = http.createServer(async (request, reply) => {
    let body = ''
    for await (const chunk of request) body += chunk
    reply.writeHead(200, {'content-type': 'text/event-stream'})
    reply.write('data: {"choices":[{"delta":{"content":"Four"')
    reply.write('}}]}\n\n')
    if (!body.includes('broken')) reply.write('data: [DONE]\n\n')
    reply.end()
  })
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  try {
    const model = new LocalModel('', '')
    model.server = {exitCode: null}
    model.url = 'http://127.0.0.1:' + server.address().port
    const signal = new AbortController().signal
    assert.deepEqual(await model.complete([{role: 'user', content: '2+2'}], signal), {text: 'Four', length: false})
    await assert.rejects(() => model.complete([{role: 'user', content: 'broken'}], signal), /finish/)
  } finally {
    server.close()
  }
})
