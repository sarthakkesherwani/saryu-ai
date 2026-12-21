'use strict'

let orbitMeterId = 0
let orbitMeterActive = false
let orbitAudio = null
let orbitVoiceTurn = 0
let orbitListening = false
let orbitWorking = false
let orbitProposal = null

function startOrbitMeter() {
  if (orbitMeterActive || orbitListening || document.hidden || $('orbit-view').hidden || capture || speaking) return
  orbitMeterActive = true
  $('orbit-mic-status').hidden = true
  post('orbitMeterStart', {id: ++orbitMeterId})
}

function stopOrbitMeter() {
  if (!orbitMeterActive) return
  orbitMeterActive = false
  ++orbitMeterId
  post('orbitMeterStop')
  if (orbitAudio) {
    cancelAnimationFrame(orbitAudio.frame)
    for (const track of orbitAudio.stream.getTracks()) track.stop()
    orbitAudio.context.close().catch(() => {})
    orbitAudio = null
  }
  window.setOrbitStrandsLevel?.(0)
}

function orbitLevel({id, level}) {
  if (!orbitMeterActive || id !== orbitMeterId || !Number.isFinite(level)) return
  window.setOrbitStrandsLevel?.(Math.max(0, Math.min(1, level)))
}

function orbitMicUnavailable(id) {
  if (orbitMeterActive && id === orbitMeterId) $('orbit-mic-status').hidden = false
}

// Electron sends this event after enabling audio access for the local Orbit page.
async function startBrowserOrbitMeter(id) {
  if (!orbitMeterActive || orbitListening || id !== orbitMeterId || orbitAudio) return
  let stream
  let context
  try {
    stream = await navigator.mediaDevices.getUserMedia({audio: true, video: false})
    if (!orbitMeterActive || orbitListening || id !== orbitMeterId) {
      for (const track of stream.getTracks()) track.stop()
      return
    }
    context = new AudioContext()
    const analyser = context.createAnalyser()
    analyser.fftSize = 1024
    context.createMediaStreamSource(stream).connect(analyser)
    const audio = {context, stream, frame: 0}
    orbitAudio = audio
    const samples = new Float32Array(analyser.fftSize)
    let last = 0
    function measure(time) {
      if (orbitAudio !== audio) return
      if (time - last >= 40) {
        analyser.getFloatTimeDomainData(samples)
        let power = 0
        for (const sample of samples) power += sample * sample
        const db = 10 * Math.log10(Math.max(power / samples.length, 1e-10))
        orbitLevel({id, level: (db + 51) / 38})
        last = time
      }
      audio.frame = requestAnimationFrame(measure)
    }
    stream.getAudioTracks().forEach(track => track.addEventListener('ended', () => {
      if (orbitAudio === audio) {
        window.setOrbitStrandsLevel?.(0)
        orbitMicUnavailable(id)
      }
    }, {once: true}))
    await context.resume()
    if (orbitAudio === audio) audio.frame = requestAnimationFrame(measure)
  } catch {
    for (const track of stream?.getTracks() ?? []) track.stop()
    if (context && context.state !== 'closed') context.close().catch(() => {})
    if (orbitAudio?.context === context) orbitAudio = null
    orbitMicUnavailable(id)
  }
}

function orbitCommandStatus(text) {
  if (typeof text !== 'string' || !text) return
  if ($('orbit-view').hidden) return
  $('orbit-command').hidden = false
  $('orbit-command-status').textContent = text
}

const orbitStateHints = {
  idle: 'Speak',
  listening: 'Listening',
  working: 'Working',
  proposal: 'Speak',
  error: 'Try again',
}

// The globe itself is the large voice target; the state also colours its ring.
function setOrbitState(state) {
  const view = $('orbit-view')
  view.dataset.orbitState = state
  const listening = state === 'listening'
  const globe = $('orbit-globe')
  globe.setAttribute('aria-pressed', String(listening))
  globe.title = listening ? 'Cancel Orbit voice command' : 'Speak an Orbit command'
  globe.setAttribute('aria-label', globe.title)
  $('orbit-globe-hint').textContent = orbitStateHints[state] || orbitStateHints.idle
}

function orbitStatusEvent(text) {
  if ($('orbit-view').hidden) return
  if (!orbitListening && !orbitWorking && !orbitProposal && $('orbit-command').hidden) return
  orbitCommandStatus(text)
  if (!orbitListening && !orbitProposal && typeof text === 'string') {
    const pending =
      /(?:…|\.\.\.)$/.test(text) ||
      /^(?:Opening|Writing|Checking|Repairing|Reading|Planning|Preparing|Searching|Working|Drafting|Step |Orbit is still working|Wait or choose Stop)/i.test(text)
    orbitWorking = pending
    setOrbitState(pending ? 'working' : 'idle')
  }
}

function setOrbitProposal(proposal) {
  orbitProposal = proposal
  const actions = $('orbit-command-actions')
  if (!proposal) {
    actions.hidden = true
    return
  }
  $('orbit-confirm').textContent =
    proposal.kind === 'project' ? 'New folder' : proposal.kind === 'search' ? 'Search' : 'Confirm'
  $('orbit-confirm').hidden = false
  $('orbit-choose-folder').hidden = proposal.kind !== 'project'
  $('orbit-command-cancel').hidden = false
  actions.hidden = false
  if (proposal.label) orbitCommandStatus(proposal.label)
}

function orbitProposalEvent(value) {
  if ($('orbit-view').hidden) return
  if (!value || typeof value !== 'object') {
    setOrbitProposal(null)
    setOrbitState(orbitListening ? 'listening' : orbitWorking ? 'working' : 'idle')
    return
  }
  orbitWorking = true
  setOrbitProposal(value)
  if (!value.label) orbitCommandStatus('Confirm this action?')
  setOrbitState('proposal')
}

function setOrbitVoiceButton(listening) {
  const button = $('orbit-voice')
  button.setAttribute('aria-pressed', String(listening))
  button.title = listening ? 'Cancel Orbit voice command' : 'Speak an Orbit command'
  button.setAttribute('aria-label', button.title)
  button.innerHTML = icon(listening ? 'stop' : 'mic')
}

function stopOrbitListening() {
  orbitListening = false
  ++orbitVoiceTurn
  setOrbitVoiceButton(false)
}

function orbitVoiceEvent(event) {
  if (!orbitListening || !event || event.id !== orbitVoiceTurn) return
  if ($('orbit-view').hidden) return stopOrbitListening()
  if (event.state === 'starting' || event.state === 'listening') {
    setOrbitState('listening')
    orbitCommandStatus(event.text || 'Listening…')
    return
  }
  if (event.state === 'partial') {
    setOrbitState('listening')
    orbitCommandStatus(event.text ? '“' + event.text + '”' : 'Listening…')
    return
  }
  const text = String(event.text || '').trim()
  if (event.state === 'final') {
    stopOrbitListening()
    if (!text) {
      orbitWorking = false
      orbitCommandStatus('No words heard. Try again.')
      setOrbitState('error')
      return queueMicrotask(startOrbitMeter)
    }
    setOrbitProposal(null)
    orbitWorking = true
    orbitCommandStatus('Running “' + text.slice(0, 140) + '”…')
    setOrbitState('working')
    post('orbitRun', {text})
    return queueMicrotask(startOrbitMeter)
  }
  if (event.state === 'error') {
    stopOrbitListening()
    orbitWorking = false
    orbitCommandStatus(text || 'Speech unavailable. Check microphone access and language settings.')
    setOrbitState('error')
    return queueMicrotask(startOrbitMeter)
  }
  if (event.state === 'cancelled') {
    stopOrbitListening()
    setOrbitState(orbitProposal ? 'proposal' : orbitWorking ? 'working' : 'idle')
    queueMicrotask(startOrbitMeter)
  }
}

function cancelOrbitListening() {
  if (!orbitListening) return false
  stopOrbitListening()
  post('cancelVoice')
  if (orbitProposal) setOrbitProposal(orbitProposal)
  else {
    $('orbit-command').hidden = true
    $('orbit-command-status').textContent = ''
  }
  setOrbitState(orbitProposal ? 'proposal' : orbitWorking ? 'working' : 'idle')
  queueMicrotask(startOrbitMeter)
  return true
}

function deactivateOrbitCommand() {
  const active = orbitListening || orbitWorking || Boolean(orbitProposal)
  if (!active && $('orbit-command').hidden) return false
  if (orbitListening) stopOrbitListening()
  orbitWorking = false
  setOrbitProposal(null)
  $('orbit-command').hidden = true
  $('orbit-command-status').textContent = ''
  setOrbitState('idle')
  if (active) post('orbitStop')
  return true
}

function toggleOrbitVoice() {
  if (orbitListening) {
    cancelOrbitListening()
    return
  }
  cancelDictation()
  silence()
  stopOrbitMeter()
  orbitListening = true
  const id = ++orbitVoiceTurn
  setOrbitVoiceButton(true)
  setOrbitState('listening')
  $('orbit-command').hidden = false
  $('orbit-command-status').textContent = 'Starting microphone…'
  post('orbitListen', {id, language: $('voiceLanguage').value})
}

function clearOrbitConsole() {
  setOrbitProposal(null)
  $('orbit-command').hidden = true
  $('orbit-command-status').textContent = ''
  setOrbitVoiceButton(false)
  setOrbitState('idle')
}

function resetOrbitCommand(notifyHost = true) {
  const active = orbitListening || orbitWorking || Boolean(orbitProposal)
  if (orbitListening) {
    stopOrbitListening()
    post('cancelVoice')
  }
  if (notifyHost && active) post('orbitStop')
  orbitWorking = false
  clearOrbitConsole()
}

function confirmOrbitProposal(existing = false) {
  if (!orbitProposal) return
  if (existing && orbitProposal.kind !== 'project') return
  setOrbitProposal(null)
  setOrbitState('working')
  orbitCommandStatus(existing ? 'Choosing a folder…' : 'Working…')
  post('orbitConfirm', {existing})
}

function cancelOrbitProposal() {
  setOrbitProposal(null)
  orbitWorking = false
  setOrbitState('idle')
  orbitCommandStatus('Stopped.')
  post('orbitStop')
}

function openOrbit() {
  const view = $('orbit-view')
  if (!view.hidden || document.querySelector('dialog[open]')) return
  view.hidden = false
  setOrbitState('idle')
  $('orbit').setAttribute('aria-expanded', 'true')
  post('orbitView', {visible: true})
  window.renderOrbitStrands?.($('orbit-strands'))
  startOrbitMeter()
}

function closeOrbit(notifyHost = true) {
  const view = $('orbit-view')
  if (view.hidden) return
  const focusInOrbit = view.contains(document.activeElement)
  stopOrbitMeter()
  resetOrbitCommand(notifyHost)
  window.unmountOrbitStrands?.()
  view.hidden = true
  $('orbit').setAttribute('aria-expanded', 'false')
  post('orbitView', {visible: false})
  if (focusInOrbit) $('orbit').focus({preventScroll: true})
}

function toggleOrbit() {
  if ($('orbit-view').hidden) openOrbit()
  else closeOrbit()
}

document.getElementById('orbit-back').addEventListener('click', () => closeOrbit())
document.getElementById('orbit-globe').addEventListener('click', event => {
  if (event.isTrusted) toggleOrbitVoice()
})
document.getElementById('orbit-voice').addEventListener('click', event => {
  if (event.isTrusted) toggleOrbitVoice()
})
document.getElementById('orbit-confirm').addEventListener('click', event => {
  if (event.isTrusted) confirmOrbitProposal(false)
})
document.getElementById('orbit-choose-folder').addEventListener('click', event => {
  if (event.isTrusted) confirmOrbitProposal(true)
})
document.getElementById('orbit-command-cancel').addEventListener('click', event => {
  if (event.isTrusted) cancelOrbitProposal()
})
document.addEventListener('visibilitychange', () => {
  if (document.hidden) stopOrbitMeter()
  else startOrbitMeter()
})
document.addEventListener('keydown', event => {
  if (event.key !== 'Escape' || $('orbit-view').hidden || document.querySelector('dialog[open]')) return
  event.preventDefault()
  event.stopImmediatePropagation()
  closeOrbit()
}, true)
