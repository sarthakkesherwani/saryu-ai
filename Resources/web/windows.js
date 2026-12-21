'use strict'

// This script only attaches controls when the Windows preload bridge is present.
if (window.saryuHost) {
  const statusButton = $('status')
  statusButton.title = 'Local model status'
  statusButton.removeAttribute('role')
  statusButton.tabIndex = 0
  statusButton.setAttribute('role', 'button')
  document.querySelector('.prefs-mark span').textContent = 'Runs on this PC'

  let canInstall = false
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

  document.addEventListener('keydown', event => {
    if (event.ctrlKey && event.shiftKey && event.code === 'KeyO') {
      event.preventDefault()
      toggleOrbit()
    }
  })

  window.saryuHost.onMessage(async (kind, value) => {
    switch (kind) {
      case 'orbitShow': openOrbit(); break
      case 'orbitDismiss': closeOrbit(false); break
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
