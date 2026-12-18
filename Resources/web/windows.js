'use strict'

// This script only attaches controls when the Windows preload bridge is present.
if (window.saryuHost) {
  const statusButton = $('status')
  statusButton.title = 'Local model status'
  statusButton.removeAttribute('role')
  statusButton.tabIndex = 0
  statusButton.setAttribute('role', 'button')
  document.querySelector('.prefs-mark span').textContent = 'Runs on this PC'

  const winOrbit = document.createElement('dialog')
  winOrbit.id = 'win-orbit'
  winOrbit.setAttribute('aria-labelledby', 'win-orbit-title')
  winOrbit.innerHTML = `
    <div class="row"><h2 id="win-orbit-title">Orbit</h2><button id="win-orbit-close" aria-label="Close Orbit">Close</button></div>
    <form id="win-orbit-form" class="row">
      <input id="win-orbit-input" maxlength="8000" placeholder="What should Orbit do?" aria-label="Orbit command" autofocus>
      <button id="win-orbit-voice" type="button" aria-label="Dictate an Orbit command" aria-pressed="false">${icon('mic')}</button>
      <button type="submit">Run</button>
    </form>
    <p id="win-orbit-status" role="status"></p>
    <div class="row" id="win-orbit-choice">
      <button id="win-orbit-confirm" hidden>Confirm</button>
      <button id="win-orbit-folder" hidden>Choose folder…</button>
      <button id="win-orbit-stop">Stop</button>
    </div>`
  document.body.append(winOrbit)
  const field = $('win-orbit-input')
  const micButton = $('win-orbit-voice')
  const message = $('win-orbit-status')
  const confirm = $('win-orbit-confirm')
  const folder = $('win-orbit-folder')
  let turn = 0
  let recording = false
  let canInstall = false
  const help = 'Try “Open Calculator”, “YouTube search fractions” or “VS Code me Python calculator banao”.'
  const winModel = document.createElement('dialog')
  winModel.setAttribute('aria-labelledby', 'win-model-title')
  winModel.innerHTML = `
    <div class="row"><h2 id="win-model-title">Set up the offline model</h2><button id="win-model-close">Close</button></div>
    <p id="win-model-note">Download the model once to use Study and Code offline. The download is about 1.3 GB.</p>
    <button id="win-model-download">Download model</button>`
  document.body.append(winModel)
  const download = $('win-model-download')
  $('win-model-close').onclick = () => winModel.close()
  function setup() {
    if (canInstall && !winModel.open && !document.querySelector('dialog[open]')) winModel.showModal()
  }
  statusButton.onclick = setup
  statusButton.onkeydown = event => {
    if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); setup() }
  }
  download.onclick = () => {
    if (!canInstall) return
    canInstall = false
    download.disabled = true
    post('installModel')
  }

  function setRecording(active) {
    recording = active
    micButton.setAttribute('aria-pressed', String(active))
    micButton.innerHTML = icon(active ? 'stop' : 'mic')
    micButton.setAttribute('aria-label', active ? 'Cancel Orbit dictation' : 'Dictate an Orbit command')
  }
  $('win-orbit-form').onsubmit = event => {
    event.preventDefault()
    if (!field.value.trim() || recording) return
    message.textContent = 'Working…'
    post('orbitRun', {text: field.value})
  }
  micButton.onclick = () => {
    if (recording) {
      setRecording(false)
      post('cancelVoice')
      message.textContent = 'Dictation cancelled.'
      return
    }
    setRecording(true)
    post('orbitListen', {id: ++turn, language: $('voiceLanguage').value})
  }
  $('win-orbit-close').onclick = () => winOrbit.close()
  $('win-orbit-stop').onclick = () => { setRecording(false); post('orbitStop') }
  winOrbit.addEventListener('close', () => { if (recording) post('cancelVoice'); setRecording(false) })
  confirm.onclick = () => { message.textContent = 'Working…'; post('orbitConfirm') }
  folder.onclick = () => { message.textContent = 'Choose a folder…'; post('orbitConfirm', {existing: true}) }
  document.addEventListener('keydown', event => {
    if (event.ctrlKey && event.shiftKey && event.code === 'KeyO') {
      event.preventDefault()
      openOrbit()
    }
  })

  window.saryuHost.onMessage(async (kind, value) => {
    switch (kind) {
      case 'orbitShow':
        if (document.querySelector('dialog[open]')) return
        message.textContent ||= help
        winOrbit.showModal()
        break
      case 'orbitDismiss': winOrbit.close(); break
      case 'orbitStatus': message.textContent = value; break
      case 'orbitProposal':
        confirm.hidden = !value
        folder.hidden = value?.kind !== 'project'
        if (value) {
          confirm.textContent = value.kind === 'project' ? 'New folder' : value.kind === 'search' ? 'Search' : 'Confirm'
          message.textContent = value.label
        }
        break
      case 'orbitVoice':
        if (!recording || value.id !== turn) return
        message.textContent = value.text
        if (value.state === 'final' || value.state === 'error') setRecording(false)
        if (value.state === 'final') {
          field.value = value.text
          message.textContent = 'Check the transcription and choose Run.'
          field.focus()
        }
        break
      case 'orbitPython':
        window.saryuHost.pythonResult(value.id, await checkOrbitPython(value.source))
        break
      case 'winModel':
        canInstall = value.install === true
        statusButton.textContent = value.text
        statusButton.title = value.detail || (canInstall ? 'Click to download the model' : value.text)
        statusButton.classList.toggle('setup', canInstall)
        download.disabled = !canInstall
        $('win-model-note').textContent = value.detail || (
          canInstall ? 'Download the model once to use Study and Code offline. The download is about 1.3 GB.' : value.text
        )
        break
      case 'ready':
        if (winModel.open) winModel.close()
        statusButton.classList.remove('setup')
        statusButton.title = 'Offline on this PC'
        window.receive(kind, value)
        break
      default: window.receive(kind, value)
    }
  })
  post('start')
}
