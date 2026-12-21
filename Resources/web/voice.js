'use strict'

// Keep a turn ID so a late transcription never lands in a different draft.
let voiceId = 0, capture = null, speaking = null, dictated = false, readResponse = false
function initVoice() {
  $('voiceLanguage').onchange = save
  $('voiceSend').onchange = save
  $('voiceReplies').onchange = save
  $('orbit').onclick = (e) => { if (e.isTrusted) toggleOrbit() }
  $('mic').onclick = (e) => {
    if (!e.isTrusted || busy) return
    if (capture) {
      post('finishListening')
      return
    }
    deactivateOrbitCommand()
    silence()
    stopOrbitMeter()
    capture = { id: ++voiceId, draft: q.value, auto: $('voiceSend').value === 'auto' && !q.value }
    $('mic').setAttribute('aria-pressed', 'true')
    $('mic').title = 'Finish dictation'
    $('mic').setAttribute('aria-label', $('mic').title)
    $('mic').innerHTML = icon('stop')
    q.readOnly = true
    $('voiceStatus').hidden = false
    $('voiceText').textContent = 'Preparing microphone…'
    controls()
    post('listen', { id: capture.id, language: $('voiceLanguage').value })
  }
  $('cancelVoice').onclick = cancelDictation
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && (speaking || capture)) {
      e.preventDefault()
      cancelDictation()
      silence()
    }
  }, true)
  document.addEventListener('click', (e) => {
    if (capture && !e.target.closest('#mic, #cancelVoice, #question, #voiceStatus')) cancelDictation()
  }, true)
  window.addEventListener('blur', () => {
    if (capture && $('voiceText').textContent === 'Listening…') cancelDictation()
  })
}
function resetMic() {
  capture = null
  $('mic').setAttribute('aria-pressed', 'false')
  $('mic').title = 'Dictate a question'
  $('mic').setAttribute('aria-label', $('mic').title)
  $('mic').innerHTML = icon('mic')
  $('voiceStatus').hidden = true
  q.readOnly = false
  resize()
  queueMicrotask(startOrbitMeter)
}
function cancelDictation() {
  if (!capture) return
  q.value = capture.draft
  resetMic()
  post('cancelVoice')
}
function voiceEvent(event) {
  if (!capture || event.id !== capture.id) return
  const base = capture.draft
  if (event.state === 'starting' || event.state === 'listening') {
    $('voiceText').textContent = event.text
    return
  }
  const transcript = String(event.text || '').trim()
  const preview = (base + (base && !/\s$/.test(base) ? ' ' : '') + transcript).slice(0, q.maxLength)
  if (event.state === 'partial') {
    q.value = preview
    $('voiceText').textContent = 'Listening…'
    resize()
    return
  }
  if (event.state === 'final' && transcript) {
    q.value = preview
    dictated = true
  } else {
    q.value = base
    if (event.state === 'error') notify(transcript)
  }
  const auto = capture.auto && event.state === 'final' && transcript && transcript === preview &&
    document.hasFocus() && !document.querySelector('dialog[open]')
  resetMic()
  q.focus()
  if (auto) sendDraft()
}
function silence(sendStop = true) {
  if (!speaking) return
  speaking.button.innerHTML = icon('sound') + 'Read aloud'
  speaking.button.setAttribute('aria-pressed', 'false')
  speaking = null
  if (sendStop) post('cancelVoice')
  queueMicrotask(startOrbitMeter)
}
function readAnswer(button, answer) {
  const same = button === speaking?.button
  silence()
  if (same || capture) return
  deactivateOrbitCommand()
  const text = answer.replace(/```[\s\S]*?(```|$)/g, ' Code is in the chat. ')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/[*#_`]/g, '').trim()
  if (!text) return
  stopOrbitMeter()
  speaking = { button, id: ++voiceId }
  button.innerHTML = icon('stop') + 'Stop reading'
  button.setAttribute('aria-pressed', 'true')
  post('speak', { id: speaking.id, text: text.slice(0, 6000) })
}
function orbitAction({ mode: target, draft }) {
  if (guard() || document.querySelector('dialog[open]')) return
  if (!$('orbit-view').hidden) closeOrbit(false)
  if (target === 'Settings') return $('prefs').showModal()
  if (target === 'History') return panel(true)
  if (target === 'Editor') return openLab()
  if (target !== 'Study' && target !== 'Code') return
  swap(target)
  if (draft) {
    if (q.value.trim()) return notify('Finish your draft before importing a selection.')
    setDraft(draft)
  }
}

// Generated Python runs only in the same isolated, time-limited worker as the editor.
async function checkOrbitPython(source) {
  if (isRunning) return {state:'blocked', message:'Editor is running. Try again after it stops.'}
  const result = await window.runPython(source)
  if (/EOFError: Add a line of input/.test(result))
    return {state:'input', message:'Reached input(). Interactive run needed.'}
  if (/ImportError:|ModuleNotFoundError:/.test(result))
    return {state:'blocked', message:'Module unavailable in the isolated checker.'}
  if (/^Stopped\.$|Could not start Python/.test(result))
    return {state:'blocked',message:'Python check interrupted.'}
  if (/Traceback \(most recent call last\)|(?:^|\n)\w*(?:Error|Exception):|Stopped after 5 seconds|Output limit reached|Python failed/.test(result))
    return {state:'error',message:result.slice(-800)}
  return {state:'passed', message:'Python smoke test passed.'}
}
