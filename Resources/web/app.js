'use strict'
const $ = (id) => document.getElementById(id),
  main = document.querySelector('main'),
  aside = document.querySelector('aside')
const paths = {
  mic: 'M9 5a3 3 0 0 1 6 0v7a3 3 0 0 1-6 0ZM5 10v2a7 7 0 0 0 14 0v-2M12 19v3',
  sound: 'M3 9h4l5-5v16l-5-5H3ZM16 8a6 6 0 0 1 0 8M19 5a10 10 0 0 1 0 14',
  orbit: 'M18 12a6 6 0 1 1-12 0 6 6 0 0 1 12 0ZM7 11C1 17 0 21 5 20c7-1 18-12 17-15q-1-2-6 0',
  moon: 'M20.8 14.3A9.1 9.1 0 0 1 9.7 3.2 9.1 9.1 0 1 0 20.8 14.3Z',
  sun: 'M16 12a4 4 0 1 1-8 0 4 4 0 1 1 8 0ZM12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5',
  search: 'M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0ZM16 16l5 5',
  chat: 'M4 4h16q1 0 1 2v10q0 2-2 2H9l-5 3v-3q-2 0-2-2V6q0-2 2-2Z',

  save: 'M4 3h13l4 4v14H3V3ZM7 3v6h10V3M7 21v-8h10v8',
  play: 'M6 3v18l15-9Z',
  game: 'M7 6h10q3 0 4 6l1 5q-1 5-6-1H8q-5 6-6 1l1-5q1-6 4-6ZM6 11h4m-2-2v4m7-1h.1m2.9-2h.1',
  bug: 'M6 12a6 6 0 1 1 12 0v4a6 6 0 0 1-12 0ZM8 3l2 3m6-3-2 3M2 13h4m12 0h4M3 6l4 3m14-3-4 3M3 20l4-2m14 2-4-2M12 13v8',
  panel: 'M4 3.5h16q1.5 0 1.5 1.5v14q0 1.5-1.5 1.5H4q-1.5 0-1.5-1.5V5q0-1.5 1.5-1.5ZM9 4v16',
  new: 'M11 4H5q-2 0-2 2v13q0 2 2 2h13q2 0 2-2v-6M17 4l3 3M10 14l1-4 8-8 3 3-8 8Z',
  gear: 'M10 2h4l.6 2.4 2.1.9 2.2-1.2 2.8 3-1.3 2.1.9 2.1 1.7.5v2.6l-2.2.7-.9 2 1.1 1.8-2.8 2.4-2-1.1-2 .7-.5 1.6h-3.5l-.6-2-2-.8-2.1 1.1-2.8-2.7 1.1-2.1-.9-2L1 13.5v-3l2.3-.8.8-2-1-2 2.6-2.3 2.1 1.2 1.8-.6ZM15.5 12a3.5 3.5 0 1 1-7 0 3.5 3.5 0 1 1 7 0',
  code: 'm7 6-6 6 6 6m10-12 6 6-6 6M14 4l-4 16',
  quiz: 'M3 5h18v13H9l-5 4v-4H3ZM10 10a2.2 2.2 0 1 1 3.5 1.7q-1.5.8-1.5 1.5M12 15.7v.1',
  math: 'M3 7h7M6.5 3.5v7M15 4l6 6m0-6-6 6M3 17h7m5-2h6m-6 4h6',
  bulb: 'M9 17c0-3-4-4-4-8a7 7 0 0 1 14 0c0 4-4 5-4 8ZM10 21h4m-2-4v-6l-2-2m2 2 2-2',
  book: 'M12 6Q7 3 2 5v14q5-2 10 1 5-3 10-1V5q-5-2-10 1v14',
  send: 'M12 20V4m-7 7 7-7 7 7',
  stop: 'M6 6h12v12H6Z',
  down: 'm5 9 7 7 7-7',
  x: 'm6 6 12 12M18 6 6 18',
  trash: 'M3 6h18M6 6l1 15h10l1-15M9 6V3h6v3m-5 4v7m4-7v7',
  lock: 'M5 10h14v11H5Zm3 0V7a4 4 0 1 1 8 0v3m-4 5v2',
  copy: 'M8 8h12v13H8ZM4 16H3V3h12v1',
  retry: 'M3 4v6h6M3 10a9 9 0 1 1 1 7',
}
const icon = (k) =>
  '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' +
  paths[k] +
  '" ' +
  (k === 'stop' ? 'fill="currentColor"' : '') +
  '/></svg>'
document
  .querySelectorAll('[data-icon]')
  .forEach((b) => b.insertAdjacentHTML('afterbegin', icon(b.dataset.icon)))
const post = (action, data = {}) =>
  (window.saryuHost ?? window.webkit.messageHandlers.saryu).postMessage({ action, ...data })
const q = $('question'),
  thread = $('thread'),
  send = $('send'),
  list = $('messages')
let chats = [],
  chat = null,
  mode = 'Study',
  ready = false,
  busy = false,
  live,
  reply,
  timeout
const drafts = { Study: { chat: null, text: '' }, Code: { chat: null, text: '' } }
const examplePy = 'for number in range(1, 6):\n    print(number, "squared is", number ** 2)\n'
let files = { python: examplePy, html: exampleGame },
  kind = 'python',
  isRunning = false
const save = () =>
  post('save', {
    data: {
      chats,
      voiceLanguage: $('voiceLanguage').value,
      voiceSend: $('voiceSend').value,
      voiceReplies: $('voiceReplies').value,
      level: $('level').value,
      files,
      kind,
      appearance: $('appearance').value,
      wallpaper: $('wallpaper').value,
      firstName: $('firstName').value.trim(),
    },
  })
const systemTheme = matchMedia('(prefers-color-scheme: dark)')
function applyTheme() {
  const a = $('appearance').value
  const night = a === 'night' || (a === 'system' && systemTheme.matches)
  document.documentElement.dataset.theme = night ? 'night' : 'dawn'
  document.documentElement.dataset.wallpaper = $('wallpaper').value
  $('theme').innerHTML = icon(night ? 'sun' : 'moon')
  $('theme').title = night ? 'Use day theme' : 'Use night theme'
  $('theme').setAttribute('aria-label', $('theme').title)
}
$('theme').onclick = () => {
  $('appearance').value = document.documentElement.dataset.theme === 'night' ? 'dawn' : 'night'
  applyTheme()
  save()
}
$('appearance').onchange = () => {
  applyTheme()
  save()
}
$('wallpaper').onchange = () => {
  applyTheme()
  save()
}
function greet() {
  const name = $('firstName').value.trim()
  $('welcome').querySelector('h1').textContent =
    mode === 'Code' ? 'What shall we build?' : name ? 'Hi, ' + name + '.' : 'Hi, I’m Saryu.'
}
$('firstName').oninput = greet
$('firstName').onchange = save
systemTheme.addEventListener('change', applyTheme)
applyTheme()
const el = (tag, name = '', text = '') => {
  let e = document.createElement(tag)
  e.className = name
  e.textContent = text
  return e
}
function notify(text) {
  $('toast').textContent = text
  $('toast').hidden = false
  clearTimeout(timeout)
  timeout = setTimeout(() => ($('toast').hidden = true), 2800)
}
function copy(text) {
  post('copy', { text })
  notify('Copied')
}
const md = window.markdownit({ html: false, linkify: false, breaks: true })
md.disable(['image', 'link', 'autolink'])
function render(target, text) {
  const math = []
  const protectedText = text.replace(
    /\x60\x60\x60[\s\S]*?(?:\x60\x60\x60|$)|\x60[^\n\x60]*\x60|\$\$[\s\S]+?\$\$|\\\[[\s\S]+?\\\]|\\\([^\n]+?\\\)|\$[^$\n]+?\$/g,
    (s) => {
      if (s.startsWith(String.fromCharCode(96))) return s
      const display = s.startsWith('$$') || s.startsWith('\\['),
        d = s.startsWith('$') && !display ? 1 : 2
      try {
        const html = katex.renderToString(s.slice(d, -d).trim(), {
          displayMode: display,
          trust: false,
          throwOnError: true,
          maxSize: 12,
          maxExpand: 200,
        })
        return 'SARMath' + (math.push(html) - 1) + 'EndMath'
      } catch {
        return s
      }
    },
  )
  target.innerHTML = md
    .render(protectedText)
    .replace(/SARMath(\d+)EndMath/g, (s, i) => math[i] || s)
  const blocks = [...target.querySelectorAll('pre code')].map((block) => ({
    block,
    code: block.textContent,
    lang: block.className.replace(/^language-/, '').toLowerCase(),
  }))
  for (const { block, code, lang } of blocks) {
    if (lang && hljs.getLanguage(lang))
      block.innerHTML = hljs.highlight(code, { language: lang, ignoreIllegals: true }).value
    const bar = el('div', 'codebar')
    bar.append(el('span', '', lang || 'Code'))
    const html = /^(html5?|htm|xml)$/.test(lang) || /^\s*<(!doctype html|html|body)/i.test(code)
    const py = /^(py|python3?|python-repl)$/.test(lang)
    if (py || html) {
      let source = code
      if (html && blocks.filter((b) => b.lang === 'html').length === 1) {
        const css = blocks.find((b) => b.lang === 'css')?.code,
          js = blocks.find((b) => /^(javascript|js)$/.test(b.lang))?.code
        if (css && !source.includes('<style')) source = '<style>' + css + '</style>\n' + source
        if (js && !/<script(?![^>]*src=)/i.test(source)) source += '\n<script>' + js + '</script>'
      }
      const edit = el('button', '', 'Edit')
      edit.onclick = () => openLab(py ? 'python' : 'html', source)
      const launch = el('button', 'launch')
      launch.innerHTML = icon('play') + (py ? 'Run' : 'Preview')
      launch.onclick = (e) => {
        if (!e.isTrusted) return
        if (html) post('preview', { html: source })
        else if (openLab('python', source)) runLab()
      }
      bar.append(edit, launch)
      if (html && !target.preview) target.preview = () => post('preview', { html: source })
    }
    const b = el('button')
    b.innerHTML = icon('copy') + 'Copy code'
    b.onclick = () => copy(code)
    bar.append(b)
    block.parentNode.prepend(bar)
  }
}
const examples = {
  Study: [
    ['book', 'Explain a topic', 'Explain photosynthesis in simple words with an example.'],
    ['math', 'Solve maths', 'Solve 3x + 7 = 22 and show me each step.'],
    ['quiz', 'Quiz me', 'Quiz me on the solar system, one question at a time.'],
    ['bulb', 'Get a hint', 'Give me a hint for solving 5x − 4 = 21.'],
  ],
  Code: [
    [
      'game',
      'Make a game',
      'Create a clicker game. Show a gold coin button, move it to a random spot inside the screen with position fixed each time I click it, add one point to my score, and include a separate reset button.',
    ],
    ['code', 'Write Python', 'Write a Python program to check if a number is even or odd.'],
    ['bug', 'Fix a bug', 'Find the bug in this code and explain the fix.\n\n'],
    ['play', 'Try Star Catch', null],
  ],
}
function setDraft(text) {
  cancelDictation()
  dictated = false
  q.value = text
  resize()
  q.focus()
  q.setSelectionRange(q.value.length, q.value.length)
}
function setMode(name) {
  mode = name === 'Code' ? 'Code' : 'Study'
  const coding = mode === 'Code'
  $('codeTab').setAttribute('aria-pressed', String(coding))
  $('studyTab').setAttribute('aria-pressed', String(!coding))
  document.body.dataset.mode = mode
  greet()
  q.spellcheck = !coding
  $('examples').replaceChildren()
  for (const [sym, label, example] of examples[mode]) {
    const b = el('button')
    b.innerHTML = icon(sym) + label
    b.onclick = (e) => {
      if (!e.isTrusted) return
      if (example === null) {
        post('preview', { html: exampleGame })
        return
      }
      setDraft(example)
    }
    $('examples').append(b)
  }
}
function swap(target) {
  if (guard() || target === mode) return
  drafts[mode] = { chat, text: q.value }
  show(drafts[target].chat, target, drafts[target].text)
}
$('studyTab').onclick = () => swap('Study')
$('codeTab').onclick = () => swap('Code')
document.addEventListener('click', (e) => {
  if (innerWidth <= 940 && !aside.hidden && !e.target.closest('aside,#toggle,dialog')) panel(false)
})
document.addEventListener('keydown', (e) => {
  if (e.isTrusted && e.key === 'Escape' && !document.querySelector('dialog[open]') && busy)
    post('stop')
})
function controls() {
  const quiz = mode === 'Study' && chat?.quizzing
  $('mic').disabled = busy
  send.disabled = !!capture || !busy && (!ready || !q.value.trim())
  send.innerHTML = icon(busy ? 'stop' : 'send')
  send.title = busy ? 'Stop reply' : 'Send'
  send.setAttribute('aria-label', send.title)
  $('clear').disabled = busy || !chats.length
  $('openEditor').hidden = mode !== 'Code'
  $('hint').hidden = mode === 'Code' || !chat
  $('quiz').hidden = mode === 'Code' || !chat || quiz
  $('quizEnd').hidden = !quiz
  $('quizEnd').disabled = busy
  q.placeholder =
    mode === 'Code'
      ? 'Describe your idea or paste some code…'
      : quiz
        ? 'Your answer, or ask for a hint…'
        : chat
          ? 'Ask a follow-up…'
          : 'What would you like to learn today?'
}
function resize() {
  q.style.height = 'auto'
  q.style.height = q.scrollHeight + 'px'
  q.classList.toggle('tall', q.scrollHeight > 82)
  controls()
}
q.oninput = () => { if (!q.value.trim()) dictated = false; resize() }
q.onkeydown = (e) => {
  if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) {
    e.preventDefault()
    if (e.isTrusted && !busy && !e.repeat) submit(e)
  }
}
$('composer').onsubmit = (e) => e.preventDefault()
send.onclick = (e) => {
  if (!e.isTrusted) return
  if (busy) post('stop')
  else submit(e)
}
$('hint').onclick = () =>
  setDraft(
    q.value.trim()
      ? 'Give me a hint for this problem.\n' + q.value
      : 'Give me a hint without revealing the answer.',
  )
$('quiz').onclick = () =>
  setDraft(q.value.trim() ? 'Quiz me on ' + q.value : 'Quiz me on what we just discussed.')
$('quizEnd').onclick = () => {
  if (chat && !busy) {
    chat.quizzing = false
    controls()
    save()
    q.focus()
  }
}
function guard() {
  if (busy) notify('Stop the current reply first.')
  return busy
}
function show(c, target = mode, draft = '') {
  if (guard()) return
  cancelDictation()
  silence()
  chat = c
  setMode(c?.mode || target)
  list.replaceChildren()
  main.classList.toggle('empty', !chat)
  if (chat) for (const m of chat.messages) message(m)
  historyList()
  setDraft(draft)
  thread.scrollTop = thread.scrollHeight
  if (innerWidth <= 940 && !aside.hidden) panel(false)
}
function historyList() {
  $('brand').textContent = chat
    ? chat.messages[0].text.split('\n')[0].trim().slice(0, 100)
    : 'Saryu AI'
  const h = $('history')
  h.replaceChildren()
  const query = $('filter').value.trim().toLocaleLowerCase()
  const matches = query
    ? chats.filter((c) => c.messages.some((m) => m.text.toLocaleLowerCase().includes(query)))
    : chats
  if (chats.length && !matches.length) h.append(el('p', '', 'No matching chats.'))
  if (!chats.length) h.append(el('p', '', 'No chats yet.'))
  for (const c of matches) {
    const row = el('div', 'chat' + (c === chat ? ' active' : '')),
      b = el('button', '', c.messages[0].text.slice(0, 90)),
      del = el('button')
    b.title = b.textContent
    const name = el('span', '', b.textContent)
    b.innerHTML = icon(c.mode === 'Code' ? 'code' : 'chat')
    b.append(name)
    b.onclick = () => {
      if (!busy && mode !== c.mode) drafts[mode] = { chat, text: q.value }
      show(c)
    }
    del.innerHTML = icon('trash')
    del.title = 'Delete chat'
    del.setAttribute('aria-label', 'Delete chat')
    del.onclick = () => remove(c)
    row.append(b, del)
    h.append(row)
  }
}
function remove(c) {
  if (guard()) return
  const modal = $('confirm')
  modal.querySelector('h2').textContent = c ? 'Delete this chat?' : 'Delete all chats?'
  $('remove').onclick = () => {
    chats = c ? chats.filter((i) => i !== c) : []
    modal.close()
    $('prefs').close()
    for (const key of Object.keys(drafts))
      if (!c || drafts[key].chat === c) drafts[key] = { chat: null, text: '' }
    if (!c || c === chat) show(null)
    else historyList()
    save()
  }
  modal.showModal()
}
$('new').onclick = () => show(null)
function panel(open) {
  aside.hidden = !open
  $('toggle').setAttribute('aria-expanded', String(open))
  if (open) {
    historyList()
    $('filter').focus()
  } else {
    $('filter').value = ''
    q.focus()
  }
}
$('filter').oninput = historyList
$('toggle').onclick = () => panel(aside.hidden)
$('hideHistory').onclick = () => panel(false)
document.addEventListener('keydown', (e) => {
  if (document.querySelector('dialog[open]')) return
  if (e.metaKey && e.shiftKey && e.code === 'KeyH') {
    e.preventDefault()
    panel(aside.hidden)
  }
  if (e.key === 'Escape' && !busy && !aside.hidden) panel(false)
})
$('settings').onclick = () => $('prefs').showModal()
$('level').onchange = save
$('clear').onclick = () => remove(null)
document.querySelectorAll('.close').forEach((b) => (b.onclick = () => b.closest('dialog').close()))
function message(m) {
  if (m.role === 'user') {
    list.append(el('div', 'user', m.text))
    return
  }
  const row = el('div', 'assistant'),
    head = el('div', 'byline'),
    body = el('div', 'body')
  head.innerHTML = '<img src="saryu.svg" alt="">Saryu'
  row.append(head, body)
  list.append(row)
  if (m === reply && busy) {
    body.append(el('span', 'wait', 'Thinking…'))
    return body
  }
  finish(body, m)
}
function finish(body, m) {
  render(body, m.text)
  if (m.note) body.after(el('div', 'note', m.note))
  const actions = el('div', 'actions')
  if (body.preview && body.querySelectorAll('pre').length > 1) {
    const play = el('button', 'quick')
    play.innerHTML = icon('play') + 'Preview'
    play.onclick = (e) => {
      if (e.isTrusted) body.preview()
    }
    actions.append(play)
  }
  if (m.text && !body.preview) {
    const b = el('button')
    b.innerHTML = icon('copy') + 'Copy'
    b.onclick = () => copy(m.text)
    actions.append(b)
  }
  if (m.text) {
    const speak = el('button', 'readAnswer')
    speak.innerHTML = icon('sound') + 'Read aloud'
    speak.setAttribute('aria-pressed', 'false')
    speak.onclick = (e) => { if (e.isTrusted) readAnswer(speak, m.text) }
    actions.append(speak)
    if (readResponse && m === reply && !m.note) readAnswer(speak, m.text)
  }
  if (chat.messages.at(-1) === m) {
    const b = el('button')
    b.innerHTML = icon('retry') + 'Try again'
    b.className = 'retry'
    b.onclick = (e) => {
      if (!e.isTrusted || !ready || guard()) return
      chat.messages.pop()
      body.parentNode.remove()
      submit(e, m.mode || mode)
    }
    actions.append(b)
  }
  body.parentNode.append(actions)
}
function intent(text) {
  const prompt = text.trim().toLowerCase()
  if (mode === 'Code') {
    if (
      /\b(python|pygame|java|swift|unity|godot|lua|rust|explain|why|review)\b|\bc[+#]/i.test(prompt)
    )
      return 'Code'
    if (
      /\b(game|clicker|platformer|arcade|playable|tic.tac.toe|pong|snake|flappy|minesweeper|tetris|brick breaker)\b/i.test(
        prompt,
      ) ||
      (chat?.messages.at(-2)?.mode === 'Game' &&
        !/\b(new|different|another) (project|program|script|task|question)\b/.test(prompt))
    )
      return 'Game'
    return 'Code'
  }
  if (/\b(hints?|clue|nudge)\b/.test(prompt) && !/\b(no|without) hints?\b/.test(prompt))
    return 'Hints'
  if (
    /\b(quiz me|test me|quiz on|quiz about|ask me (a |some )?questions?|start a quiz)\b/.test(
      prompt,
    ) ||
    /^quiz\b/.test(prompt)
  )
    return 'Quiz'
  if (
    chat?.quizzing &&
    !/^(stop|end|exit|explain|solve|what is|how do|give me the answer|help me with)\b/.test(prompt)
  )
    return 'Quiz'
  return 'Study'
}
function submit(event, retryMode) {
  if (event.isTrusted) sendDraft(retryMode)
}
function sendDraft(retryMode) {
  if (capture || !ready || busy || (!retryMode && !q.value.trim())) return
  deactivateOrbitCommand()
  silence()
  readResponse = !retryMode && dictated && $('voiceReplies').value === 'on'
  dictated = false
  if (!chat) chat = { mode, messages: [] }
  if (!retryMode) {
    const m = { role: 'user', text: q.value.trim() }
    chat.messages.push(m)
    message(m)
    q.value = ''
  }
  const last = chat.messages.at(-1)
  if (!last || last.role !== 'user' || !last.text.trim()) return
  busy = true
  const request = retryMode || intent(last.text)
  const previousMode = chat.quizzing ? 'Quiz' : ''
  if (request !== 'Hints') chat.quizzing = request === 'Quiz'
  chat.mode = mode
  chats = [chat, ...chats.filter((c) => c !== chat)]
  main.classList.remove('empty')
  list.querySelector('.retry')?.remove()
  const messages = chat.messages.slice(-15).map(({ role, text }) => ({ role, text }))
  messages.at(-1).previousMode = retryMode ? last.previousMode || '' : previousMode
  last.previousMode = messages.at(-1).previousMode
  reply = { role: 'assistant', text: '', mode: request }
  chat.messages.push(reply)
  live = message(reply)
  historyList()
  resize()
  thread.scrollTop = thread.scrollHeight
  save()
  post('ask', { messages, mode: request, level: $('level').value })
}
window.receive = (kindOfEvent, value) => {
  if (kindOfEvent === 'voice') return voiceEvent(value)
  if (kindOfEvent === 'silence' && speaking?.id === value) return silence(false)
  if (kindOfEvent === 'openOrbit') return toggleOrbit()
  if (kindOfEvent === 'orbitLevel') return orbitLevel(value)
  if (kindOfEvent === 'orbitMicUnavailable') return orbitMicUnavailable(value)
  if (kindOfEvent === 'orbitMicReady') return startBrowserOrbitMeter(value)
  if (kindOfEvent === 'orbitVoice') return orbitVoiceEvent(value)
  if (kindOfEvent === 'orbitStatus') return orbitStatusEvent(value)
  if (kindOfEvent === 'orbitProposal') return orbitProposalEvent(value)
  if (kindOfEvent === 'orbitAction') return orbitAction(value)
  if (kindOfEvent === 'state') {
    $('voiceLanguage').value = value.voiceLanguage === 'hi-IN' ? 'hi-IN' : 'en-IN'
    $('voiceSend').value = value.voiceSend === 'auto' ? 'auto' : 'review'
    $('voiceReplies').value = value.voiceReplies === 'off' ? 'off' : 'on'
    $('wallpaper').value = value.wallpaper === 'river' ? 'river' : 'plain'
    $('firstName').value = (value.firstName || '').slice(0, 25)
    greet()
    $('appearance').value = ['system', 'night', 'dawn'].includes(value.appearance)
      ? value.appearance
      : 'dawn'
    applyTheme()
    chats = value.chats || []
    for (const c of chats) {
      if (c.mode === 'Quiz' || c.mode === 'Hints') {
        c.quizzing = c.mode === 'Quiz'
        c.mode = 'Study'
      }
      const m = c.messages.at(-1)
      if (m?.role === 'assistant' && !m.text && !m.note)
        m.note = 'Reply interrupted. Click Try again to resume.'
    }
    if (
      value.files &&
      typeof value.files.python === 'string' &&
      typeof value.files.html === 'string'
    )
      files = value.files
    kind = value.kind === 'html' ? 'html' : 'python'
    $('level').value = value.level || 'Automatic'
    historyList()
    controls()
  }
  if (kindOfEvent === 'new' && !document.querySelector('dialog[open]')) show(null)
  if (kindOfEvent === 'ready') {
    ready = true
    $('status').textContent = typeof value === 'string' && value ? value : 'On this Mac'
    $('status').className = 'ok'
    controls()
  }
  if (kindOfEvent === 'failed') {
    $('status').textContent = 'Model unavailable'
    notify('Couldn’t open the model. Quit and reopen Saryu AI.')
  }
  if (kindOfEvent === 'warning') {
    if ($('lab').open) $('labNote').textContent = value
    else notify(value)
  }
  if ((kindOfEvent === 'token' || kindOfEvent === 'end') && busy) {
    const bottom = thread.scrollHeight - thread.scrollTop - thread.clientHeight < 92
    if (kindOfEvent === 'token') {
      reply.text += value
      live.style.whiteSpace = 'pre-wrap'
      live.classList.toggle('writingCode', reply.mode === 'Game')
      live.textContent = reply.text
    } else {
      busy = false
      live.style.whiteSpace = ''
      live.classList.remove('writingCode')
      const note = {
        1: 'Reply stopped.',
        2: 'Reply length reached. Ask Saryu to continue.',
        '-1': 'This question is too long. Try a shorter section.',
        '-2': 'Couldn’t generate a reply. Try again.',
      }[value]
      if (note || !reply.text) reply.note = note || 'No reply. Try again.'
      if (reply.mode === 'Quiz')
        reply.text = reply.text.replace(/\*\*/g, '').replace(/^(Question 1\.) +/, '$1 ')
      finish(live, reply)
      readResponse = false
      controls()
      save()
      reply = null
    }
    if (bottom) thread.scrollTop = thread.scrollHeight
  }
}
const lab = $('lab'),
  source = $('source'),
  input = $('input'),
  result = $('result')
let importSource = null,
  saveTimer = 0,
  runId = 0
function labControls() {
  const html = kind === 'html'
  $('language').value = kind
  $('language').disabled = isRunning
  $('doRun').innerHTML =
    icon(isRunning ? 'stop' : 'play') + (isRunning ? 'Stop' : html ? 'Preview' : 'Run')
  $('doRun').disabled = !source.value.trim() && !isRunning
  $('saveFile').disabled = !source.value.trim()
  $('getHelp').disabled = isRunning || !source.value.trim() || busy
  $('pythonIO').hidden = html
  $('labNote').textContent = html
    ? 'Offline preview · Use inline CSS and JavaScript.'
    : 'MicroPython · Basic Python only · 5 second limit'
  $('gutter').textContent = source.value
    .split('\n')
    .map((_, i) => i + 1)
    .join('\n')
  paintSource()
  $('gutter').scrollTop = source.scrollTop
}
function loadSource() {
  source.value = importSource?.kind === kind ? importSource.text : files[kind]
  input.value = ''
  result.textContent = 'Click Run to test your code.'
  labControls()
  source.scrollTop = source.scrollLeft = 0
  source.focus()
}
function openLab(type = kind, code) {
  if (lab.open) return false
  importSource = code == null ? null : { kind: type, text: code }
  kind = type
  lab.showModal()
  loadSource()
  return true
}
$('language').onchange = () => {
  kind = $('language').value
  loadSource()
}
$('openEditor').onclick = () => openLab()
function syncSource() {
  $('gutter').scrollTop = source.scrollTop
  $('colored').scrollTop = source.scrollTop
  $('colored').scrollLeft = source.scrollLeft
}
function paintSource() {
  const code = source.value + '\n'
  if (code.length <= 50000)
    $('colored').innerHTML = hljs.highlight(code, { language: kind, ignoreIllegals: true }).value
  else $('colored').textContent = code
  syncSource()
}
source.onscroll = syncSource
source.oninput = () => {
  if (importSource?.kind === kind) importSource.text = source.value
  else {
    files[kind] = source.value
    clearTimeout(saveTimer)
    saveTimer = setTimeout(save, 350)
  }
  labControls()
  if (importSource?.kind === kind) $('labNote').textContent = 'Save a copy to keep your edits.'
}
source.onkeydown = (e) => {
  if (e.key === 'Tab' && !e.shiftKey) {
    e.preventDefault()
    source.setRangeText('    ', source.selectionStart, source.selectionEnd, 'end')
    source.oninput()
  }
  if (e.key === 'Enter' && e.metaKey && e.isTrusted && !isRunning) {
    e.preventDefault()
    runLab()
  }
}
async function runLab() {
  if (isRunning) {
    stopPython()
    return
  }
  if (!source.value.trim()) return
  if (kind === 'html') {
    post('preview', { html: source.value })
    return
  }
  const id = ++runId
  isRunning = true
  result.textContent = 'Running…'
  labControls()
  try {
    const text = await window.runPython(source.value, input.value)
    if (id === runId) result.textContent = text || 'Finished. Use print() to display a result.'
  } catch (e) {
    if (id === runId) result.textContent = String(e)
  } finally {
    if (id === runId) {
      isRunning = false
      labControls()
    }
  }
}
$('doRun').onclick = (e) => {
  if (e.isTrusted) runLab()
}
$('saveFile').onclick = (e) => {
  if (e.isTrusted) post('export', { kind, source: source.value })
}
$('getHelp').onclick = (e) => {
  if (!e.isTrusted || guard()) return
  const fence = String.fromCharCode(96).repeat(3)
  const snippet = source.value
  if (snippet.length > 9600) {
    $('labNote').textContent = 'Shorten the code to under 9,600 characters.'
    return
  }
  const problem =
    kind === 'python' && /error|traceback/i.test(result.textContent)
      ? '\n' + result.textContent.slice(0, 320)
      : ''
  const draft =
    'Help me understand and improve this code.\n\n' +
    fence +
    kind +
    '\n' +
    snippet +
    '\n' +
    fence +
    problem
  lab.close()
  if (mode !== 'Code') swap('Code')
  setDraft(draft)
  q.setSelectionRange(0, draft.indexOf('\n'))
}
lab.onclose = () => {
  if (isRunning) {
    ++runId
    stopPython()
    isRunning = false
  }
  importSource = null
  clearTimeout(saveTimer)
  save()
}
initVoice()
show(null)
if (!window.saryuHost) post('start')
matchMedia('(max-width:940px)').addEventListener('change', (e) => {
  if (e.matches && !aside.hidden) panel(false)
})
