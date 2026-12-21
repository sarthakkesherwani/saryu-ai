'use strict'

let orbitMeterId = 0
let orbitMeterActive = false
let orbitAudio = null

function startOrbitMeter() {
  if (orbitMeterActive || document.hidden || $('orbit-view').hidden || capture || speaking) return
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
  if (!orbitMeterActive || id !== orbitMeterId || orbitAudio) return
  let stream
  let context
  try {
    stream = await navigator.mediaDevices.getUserMedia({audio: true, video: false})
    if (!orbitMeterActive || id !== orbitMeterId) {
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

function openOrbit() {
  const view = $('orbit-view')
  if (!view.hidden || document.querySelector('dialog[open]')) return
  view.hidden = false
  $('orbit').setAttribute('aria-expanded', 'true')
  post('orbitView', {visible: true})
  window.renderOrbitStrands?.($('orbit-strands'))
  startOrbitMeter()
}

function closeOrbit() {
  const view = $('orbit-view')
  if (view.hidden) return
  const focusInOrbit = view.contains(document.activeElement)
  stopOrbitMeter()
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

document.getElementById('orbit-back').addEventListener('click', closeOrbit)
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
