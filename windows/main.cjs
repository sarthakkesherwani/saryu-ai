'use strict'
const {app, BrowserWindow, clipboard, dialog, ipcMain, session, shell} = require('electron')
const {spawn} = require('node:child_process')
const fs = require('node:fs/promises')
const path = require('node:path')
const {pathToFileURL} = require('node:url')
const {randomUUID} = require('node:crypto')
const {LocalModel, downloadModel} = require('./model.cjs')
const orbit = require('./orbit.cjs')

app.setAppUserModelId('local.saryu.study.windows')
app.commandLine.appendSwitch('force-webrtc-ip-handling-policy', 'disable_non_proxied_udp')
if (!app.requestSingleInstanceLock()) app.quit()
else app.on('second-instance', () => {
  if (win?.isMinimized()) win.restore()
  win?.focus()
})

const assets = app.isPackaged ? process.resourcesPath : path.join(__dirname, '..', 'Resources')
const runtime = app.isPackaged ? path.join(assets, 'runtime') : path.join(__dirname, 'runtime')
const entry = path.join(assets, 'web', 'index.html')
const entryURL = pathToFileURL(entry).href
const stateFile = path.join(app.getPath('userData'), 'chats.json')
const modelFile = path.join(app.getPath('userData'), 'Saryu-AI-2B.gguf')
const model = new LocalModel(path.join(runtime, 'llama-server.exe'), modelFile)
const powershell = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe')

let win, game, voice, speech, loading, generation, proposal
let modelReady = false
let orbitVisible = false
let orbitMicId = null
let stateQueue = Promise.resolve()
const pythonChecks = new Map()
const send = (kind, value) => {
  if (win && !win.isDestroyed()) win.webContents.send('saryu:event', kind, value)
}
const status = text => send('orbitStatus', text)
const isMain = event => event.sender === win?.webContents && event.senderFrame?.parent === null && event.senderFrame?.url === entryURL
const textOK = (value, max) => typeof value === 'string' && value.length <= max && !!value.trim()

function invokeWindows(mode, {language, input, signal, timeout = 22_000, onStart} = {}) {
  return new Promise((resolve, reject) => {
    if (process.platform !== 'win32') return reject(Error('This action requires Windows.'))
    if (signal?.aborted) return reject(Error('Stopped.'))
    const file = mode === 'controls' ? 'controls.ps1' : 'speech.ps1'
    const args = ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', path.join(__dirname, file)]
    if (mode !== 'controls') args.push('-Mode', mode)
    if (language) args.push('-Language', language)
    // Copy the fixed script out of ASAR before invoking native Windows PowerShell.
    const script = app.isPackaged ? path.join(process.resourcesPath, 'app.asar.unpacked', file) : args[5]
    args[5] = script
    const child = spawn(powershell, args, {windowsHide: true, signal, stdio: ['pipe', 'pipe', 'pipe']})
    let output = ''
    let errors = ''
    const timer = setTimeout(() => child.kill(), timeout)
    child.stdout.setEncoding('utf8').on('data', data => { output += data; if (output.length > 1_000_000) child.kill() })
    child.stderr.setEncoding('utf8').on('data', data => { errors = (errors + data).slice(-1800) })
    child.stdin.on('error', () => {})
    child.stdin.end(input)
    child.once('spawn', () => onStart?.())
    child.once('error', error => { clearTimeout(timer); reject(error) })
    child.once('close', code => {
      clearTimeout(timer)
      if (code !== 0) reject(Error(errors.trim() || 'Windows did not complete the action.'))
      else resolve(output.trim())
    })
  })
}

function cancelVoice() {
  voice?.abort.abort()
  voice = null
  speech?.abort()
  speech = null
}

function listen(message) {
  if (!Number.isSafeInteger(message.id)) return
  cancelVoice()
  const abort = new AbortController()
  const turn = {id: message.id, abort, orbit: message.action === 'orbitListen'}
  voice = turn
  const deliver = (state, text) => send(turn.orbit ? 'orbitVoice' : 'voice', {id: turn.id, state, text})
  deliver('starting', 'Preparing microphone…')
  invokeWindows('listen', {signal: abort.signal, language: message.language === 'hi-IN' ? 'hi-IN' : 'en-US',
    onStart: () => { if (voice === turn) deliver('listening', 'Listening…') }
  }).then(text => {
    if (voice === turn) deliver(text ? 'final' : 'error', text || 'No words heard. Try again.')
  }).catch(() => {
    if (voice === turn) deliver('error', 'Speech unavailable. Check microphone access and Windows speech language settings.')
  }).finally(() => {
    if (voice === turn) voice = null
  })
}

function startModel(install) {
  if (loading || modelReady) return
  const abort = new AbortController()
  loading = abort
  void (async () => {
    try {
      let present = true
      try { await fs.access(modelFile) } catch { present = false }
      if (!present && !install) {
        send('winModel', {text: 'Set up offline model', install: true})
        return
      }
      await fs.mkdir(path.dirname(modelFile), {recursive: true})
      if (install) await downloadModel(modelFile, text => send('winModel', {text}), abort.signal)
      send('winModel', {text: 'Loading local model…'})
      await model.start(abort.signal)
      modelReady = true
      send('ready', 'On this PC')
    } catch (error) {
      if (!abort.signal.aborted) send('winModel', {text: 'Model setup needs attention', detail: error.message, install: true})
    } finally {
      loading = null
    }
  })()
}

function withModel(job, origin = "orbit") {
  if (!modelReady || generation) throw Error(modelReady ? 'Wait for the current reply or stop it.' : 'Set up the offline model first.')
  const abort = new AbortController()
  generation = { abort, origin }
  return Promise.resolve().then(() => job(abort.signal)).finally(() => {
    if (generation?.abort === abort) generation = null
  })
}

function ask(message) {
  const styles = {
    Study: 'Explain directly, clearly and in the language of the question. Check factual claims.',
    Quiz: 'Ask one factual question at a time. If the user answers the previous question, give brief feedback and ask the next one.',
    Hints: 'Give exactly one short hint. Leave the answer for the user to discover.',
    Code: 'Provide concise working code with a language tag on each code block. Prefer Python or self-contained HTML for beginner tasks.',
    Game: 'Return a complete small HTML game in one html fenced block. Put all CSS and JavaScript inline. Avoid external assets.'
  }
  const recent = Array.isArray(message.messages) ? message.messages.slice(-14) : []
  const turns = recent.filter(m => m && ['user', 'assistant'].includes(m.role) && textOK(m.text, 10_000))
    .map(m => ({role: m.role, content: m.text.slice(-4200)}))
  if (turns.at(-1)?.role !== 'user') { send('end', -2); return }
  while (turns.length > 1 && turns.reduce((n, item) => n + item.content.length, 0) > 8500) turns.shift()
  const requestedLevel = ['Primary school', 'Middle school', 'High school'].includes(message.level) ? ' Use ' + message.level + ' level.' : ''
  turns.unshift({role: 'system', content: 'You are Saryu AI, a local study and coding assistant. ' + (styles[message.mode] ?? styles.Study) + requestedLevel})
  try {
    withModel(signal => model.complete(turns, signal, token => send('token', token)).then(
      answer => send('end', answer.length ? 2 : 0),
      error => send('end', signal.aborted ? 1 : -2)
    ), "chat")
  } catch { send('end', -2) }
}

function checkPython(file, signal) {
  return new Promise(resolve => {
    signal.throwIfAborted()
    const id = randomUUID()
    function done(result) {
      clearTimeout(timer)
      signal.removeEventListener('abort', abort)
      pythonChecks.delete(id)
      resolve(result)
    }
    function abort() { done({state: 'blocked', message: 'Check stopped.'}) }
    const timer = setTimeout(() => done({state: 'blocked', message: 'Python checker unavailable.'}), 8000)
    signal.addEventListener('abort', abort, {once: true})
    pythonChecks.set(id, done)
    send('orbitPython', {id, source: file})
  })
}

async function openEditor(project) {
  if (process.platform === 'win32') {
    const known = [process.env.LOCALAPPDATA && path.join(process.env.LOCALAPPDATA, 'Programs', 'Microsoft VS Code', 'Code.exe'),
      process.env.ProgramFiles && path.join(process.env.ProgramFiles, 'Microsoft VS Code', 'Code.exe')].filter(Boolean)
    for (const editor of known) {
      try {
        await fs.access(editor)
        await launch(editor, [project.folder, project.file])
        return 'Opened in VS Code.'
      } catch { /* Try the next installation or reveal the file. */ }
    }
  }
  shell.showItemInFolder(project.file)
  return 'File is selected in Explorer. Standard VS Code installation was not found.'
}

async function project(spec, root, existing) {
  return withModel(async signal => {
    let source = ''
    let check = {state: 'blocked', message: ''}
    for (let attempt = 0; attempt < 3; attempt += 1) {
      status(attempt ? 'Repairing ' + spec.file + '… ' + attempt + ' of 2' : 'Writing ' + spec.file + '…')
      const prompt = attempt
        ? 'Fix this ' + spec.type + ' file. Return the whole corrected file. Error: ' + check.message + '\n' + source.slice(0, 4500)
        : spec.request
      const answer = await model.complete([
        {role: 'system', content: 'Write one self-contained ' + spec.type + ' file in a single fenced code block. Use standard language features only. Python should run in MicroPython. Use no external assets in HTML.'},
        {role: 'user', content: prompt}
      ], signal)
      source = orbit.extract(answer.text)
      if (!source || answer.length) throw Error('The file did not finish. Try a smaller project.')
      status('Checking ' + spec.file + '…')
      if (spec.type === 'python') check = await checkPython(source, signal)
      else {
        const error = orbit.checkWeb(source, spec.type)
        check = error ? {state: 'error', message: error} : {state: 'passed', message: 'Syntax check passed.'}
      }
      if (check.state !== 'error') break
    }
    signal.throwIfAborted()
    const saved = await orbit.saveProject(root, spec, source, existing)
    if (signal.aborted) return
    status('Saved ' + path.basename(saved.folder) + '/' + path.basename(saved.file) + '. ' + check.message + ' ' + await openEditor(saved))
  })
}

function launch(exe, args) {
  return new Promise((resolve, reject) => {
    const child = spawn(exe, args, {stdio: 'ignore', windowsHide: true, detached: true})
    child.once('error', reject)
    child.once('spawn', () => { child.unref(); resolve() })
  })
}

async function launchApp(name) {
  const aliases = {'chrome': 'Google Chrome', 'vs code': 'Visual Studio Code', 'vscode': 'Visual Studio Code', 'edge': 'Microsoft Edge', 'calc': 'Calculator'}
  const query = (aliases[name.toLowerCase()] || name).toLowerCase()
  const apps = JSON.parse(await invokeWindows('apps')) || []
  const matches = apps.filter(item => item.Name.toLowerCase() === query)
  const candidates = matches.length ? matches : apps.filter(item => item.Name.toLowerCase().startsWith(query))
  if (candidates.length !== 1) throw Error(candidates.length ? 'Several apps match. Use one of these names. ' + candidates.slice(0, 4).map(item => item.Name).join(', ') : 'App not found in the Windows Start menu.')
  const target = candidates[0]
  if (!textOK(target.AppID, 400) || /[\x00-\x1f"]/.test(target.AppID)) throw Error('Windows did not provide a usable app shortcut.')
  await launch(path.join(process.env.SystemRoot || 'C:\\Windows', 'explorer.exe'), ['shell:AppsFolder\\' + target.AppID])
  status('Asked Windows to open ' + target.Name + '.')
}

async function orbitCommand(value) {
  if (proposal && orbit.isConfirm(value)) { await orbitConfirm(false); return }
  if (orbit.isCancel(value)) {
    proposal = null
    cancelVoice()
    if (generation?.origin === 'orbit') generation.abort.abort()
    send('orbitProposal', null)
    status('Stopped.')
    return
  }
  proposal = null
  send('orbitProposal', null)
  const command = orbit.parse(value)
  if (!command) { status(orbit.examples); return }
  switch (command.kind) {
    case 'workspace':
    case 'draft':
      send('orbitDismiss')
      send('orbitAction', {mode: command.kind === 'draft' ? 'Study' : command.value, draft: command.kind === 'draft' ? command.value : ''})
      break
    case 'controls': {
      const aliases = {'vs code': 'Code', 'visual studio code': 'Code', 'chrome': 'chrome', 'edge': 'msedge', 'calculator': 'CalculatorApp'}
      const target = aliases[command.app.toLowerCase()] ?? command.app
      let snapshot
      try {
        snapshot = JSON.parse(await invokeWindows('controls', {input: JSON.stringify({action: 'inspect', app: target}), timeout: 9000}))
      } catch {
        status('Could not read ' + command.app + '. Open one window and try its exact title.')
        return
      }
      if (!snapshot.controls.length) { status('This window exposed no clickable controls.'); return }
      if (!command.label) {
        status(snapshot.title + ' — ' + snapshot.controls.slice(0, 12).map(item => item.name).join(' · '))
        return
      }
      const matches = snapshot.controls.filter(item => item.name.toLowerCase() === command.label.toLowerCase())
      if (matches.length !== 1) {
        status(matches.length ? 'Several controls have that name. Choose a different target.' : 'Control not found. Ask Orbit to show the controls in this app.')
        return
      }
      const {controls, ...window} = snapshot
      proposal = {kind: 'control', request: {action: 'invoke', ...window, ...matches[0]}}
      send('orbitProposal', {kind: 'control', label: 'Click “' + matches[0].name.slice(0, 80) + '” in ' + command.app + '?'})
      break
    }
    case 'open':
      await launchApp(command.value)
      break
    case 'site':
      await shell.openExternal(command.value)
      status('Opened ' + command.name + ' in your browser.')
      break
    case 'search': {
      const url = new URL(command.youtube ? 'https://www.youtube.com/results' : 'https://www.google.com/search')
      url.searchParams.set(command.youtube ? 'search_query' : 'q', command.value)
      proposal = {kind: 'search', url: url.href}
      send('orbitProposal', {kind: 'search', label: 'Search for “' + command.value.slice(0, 100) + '”?'})
      break
    }
    case 'project': {
      const spec = orbit.projectSpec(command.value)
      proposal = {kind: 'project', spec}
      send('orbitProposal', {kind: 'project', label: 'Create ' + spec.file + ' in a new folder under Documents → Saryu Projects?'})
      break
    }
  }
}

async function orbitConfirm(existing) {
  const task = proposal
  proposal = null
  send('orbitProposal', null)
  if (!task) return
  if (task.kind === 'control') {
    try {
      await invokeWindows('controls', {input: JSON.stringify(task.request), timeout: 9000})
      status('Pressed “' + task.request.name + '”.')
    } catch {
      status('Windows could not press that control. Refresh the control list and try again.')
    }
    return
  }
  if (task.kind === 'search') {
    await shell.openExternal(task.url)
    status('Opened search results.')
    return
  }
  let root = path.join(app.getPath('documents'), 'Saryu Projects')
  if (existing) {
    const choice = await dialog.showOpenDialog(win, {properties: ['openDirectory']})
    if (choice.canceled) { status('Folder selection cancelled.'); return }
    root = choice.filePaths[0]
  }
  await project(task.spec, root, existing)
}

const escape = value => value.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
async function preview(html) {
  if (!textOK(html, 800_000)) return
  if (game && !game.isDestroyed()) game.close()
  const isolated = session.fromPartition('saryu-game-' + randomUUID())
  isolated.setPermissionRequestHandler((_, __, reply) => reply(false))
  isolated.setPermissionCheckHandler(() => false)
  isolated.on('will-download', event => event.preventDefault())
  const policy = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; media-src data: blob:; connect-src 'none'; frame-src about:; form-action 'none'; base-uri 'none'"
  const source = '<meta http-equiv="Content-Security-Policy" content="' + policy + '"><style>html,body,iframe{width:100%;height:100%;border:0;margin:0;overflow:hidden}</style><iframe title="Game" sandbox="allow-scripts" srcdoc="' + escape(html) + '"></iframe>'
  const data = 'data:text/html;charset=utf-8,' + encodeURIComponent(source)
  isolated.webRequest.onBeforeRequest((detail, reply) => reply({cancel: !/^(?:data|blob|about):/.test(detail.url)}))
  game = new BrowserWindow({title: 'Saryu Game Preview', width: 810, height: 650, webPreferences: {session: isolated, sandbox: true, contextIsolation: true}})
  game.setMenu(null)
  game.webContents.setWindowOpenHandler(() => ({action: 'deny'}))
  game.webContents.on('will-frame-navigate', event => {
    if (event.url !== 'about:srcdoc') event.preventDefault()
  })
  game.webContents.on('will-attach-webview', event => event.preventDefault())
  await game.loadURL(data)
}

ipcMain.on('saryu:python', (event, id, result) => {
  if (!isMain(event) || !result || !['passed', 'error', 'blocked', 'input'].includes(result.state)) return
  pythonChecks.get(id)?.({state: result.state, message: String(result.message ?? '').slice(0, 800)})
})

ipcMain.on('saryu:message', async (event, message) => {
  if (!isMain(event) || !message || typeof message.action !== 'string') return
  try {
    switch (message.action) {
      case 'start':
        try { send('state', JSON.parse(await fs.readFile(stateFile, 'utf8'))) } catch { /* first run */ }
        startModel(false)
        break
      case 'installModel': startModel(true); break
      case 'save': {
        if (!message.data || typeof message.data !== 'object') break
        const data = JSON.stringify(message.data)
        if (data.length > 12_000_000) break
        stateQueue = stateQueue.catch(() => {}).then(async () => {
          await fs.mkdir(path.dirname(stateFile), {recursive: true})
          await fs.writeFile(stateFile + '.tmp', data)
          await fs.rename(stateFile + '.tmp', stateFile)
        })
        await stateQueue
        break
      }
      case 'ask': ask(message); break
      case 'stop': if (generation?.origin === 'chat') generation.abort.abort(); break
      case 'copy': if (textOK(message.text, 800_000)) clipboard.writeText(message.text); break
      case 'preview': await preview(message.html); break
      case 'export': {
        if (!textOK(message.source, 800_000)) break
        const isHTML = message.kind === 'html'
        const file = await dialog.showSaveDialog(win, {defaultPath: isHTML ? 'Game.html' : 'Program.py'})
        if (!file.canceled) {
          await fs.writeFile(file.filePath, message.source, 'utf8')
          send('warning', 'File saved')
        }
        break
      }
      case 'listen':
      case 'orbitListen': listen(message); break
      case 'finishListening': send('warning', 'Pause after speaking. Windows will finish the transcription.'); break
      case 'cancelVoice': cancelVoice(); break
      case 'speak': {
        if (!textOK(message.text, 6000) || !Number.isSafeInteger(message.id)) break
        cancelVoice()
        const abort = new AbortController()
        speech = abort
        invokeWindows('speak', {input: message.text, signal: abort.signal, timeout: 120_000})
          .catch(() => {})
          .finally(() => { if (speech === abort) { speech = null; send('silence', message.id) } })
        break
      }
      case 'orbit': send('orbitShow'); break
      case 'orbitView':
        orbitVisible = message.visible === true
        if (!orbitVisible) orbitMicId = null
        break
      case 'orbitMeterStart':
        if (orbitVisible && Number.isSafeInteger(message.id)) {
          cancelVoice()
          orbitMicId = message.id
          send('orbitMicReady', message.id)
        }
        break
      case 'orbitMeterStop':
        orbitMicId = null
        break
      case 'orbitRun': if (textOK(message.text, 8000)) await orbitCommand(message.text); break
      case 'orbitConfirm': await orbitConfirm(message.existing === true); break
      case 'orbitStop': proposal = null; cancelVoice(); if (generation?.origin === 'orbit') generation.abort.abort(); send('orbitProposal', null); status('Stopped.'); break
    }
  } catch (error) {
    if (message.action.startsWith('orbit')) status(error.name === 'AbortError' ? 'Stopped.' : error.message)
    else send('warning', 'Action could not finish. ' + error.message)
  }
})

app.whenReady().then(async () => {
  const isolated = session.fromPartition('saryu-main')
  const orbitAudioAllowed = (contents, permission, details) =>
    orbitVisible && orbitMicId !== null && contents === win?.webContents &&
    permission === 'media' && details.isMainFrame && details.requestingUrl === entryURL
  isolated.setPermissionCheckHandler((contents, permission, _, details) =>
    orbitAudioAllowed(contents, permission, details) && details.mediaType === 'audio')
  isolated.setPermissionRequestHandler((contents, permission, done, details) =>
    done(orbitAudioAllowed(contents, permission, details) &&
      details.mediaTypes?.length === 1 && details.mediaTypes[0] === 'audio'))
  win = new BrowserWindow({title: 'Saryu AI', width: 1100, height: 760, minWidth: 570, minHeight: 520, transparent: true,
    icon: path.join(assets, 'web', 'saryu.png'), webPreferences: {session: isolated, preload: path.join(__dirname, 'preload.cjs'), sandbox: true, contextIsolation: true}})
  win.setMenu(null)
  win.webContents.setWindowOpenHandler(() => ({action: 'deny'}))
  win.webContents.on('will-navigate', event => event.preventDefault())
  win.webContents.on('will-attach-webview', event => event.preventDefault())
  await win.loadFile(entry)
  if (process.argv.includes('--smoke-test')) {
    const ok = await win.webContents.executeJavaScript("typeof receive === 'function' && Boolean(document.querySelector('#orbit-view'))")
    app.exit(ok ? 0 : 1)
  }
}).catch(() => app.exit(1))
app.on('window-all-closed', () => app.quit())
app.on('before-quit', () => {
  loading?.abort()
  generation?.abort.abort()
  cancelVoice()
  model.close()
})
