'use strict'
const path = require('node:path')
const fs = require('node:fs/promises')
const vm = require('node:vm')

const examples = 'Try “Open Calculator”, “YouTube search fractions” or “VS Code me Python calculator banao”.'
const describe = value => value.trim().replace(/[.?!।]+$/, '').trim()
const wake = /^(?:(?:hey|ok|okay)?\s*orbit|orbit|please|pls|can you|could you|would you|ऑर्बिट|कृपया|प्लीज)\s*,?\s+/i
const spoken = value => {
  let text = String(value).trim()
  for (let i = 0; i < 4; i += 1) {
    const next = text.replace(wake, '')
    if (next === text) break
    text = next
  }
  return text
}
const confirmWord = value => /^(?:yes|yes please|ok|okay|confirm|confirm karo|haan|ha|हाँ|हां|पुष्टि करो|कन्फर्म)$/i.test(describe(spoken(value)))
const cancelWord = value => /^(?:no|nope|cancel|cancel karo|stop|never mind|nahi|nahin|ruk jao|ruko|नहीं|रद्द करो|रुको|स्टॉप)$/i.test(describe(spoken(value)))

function parse(input) {
  const text = spoken(input)
  if (!text || text.length > 8000) return null
  const hasCode = /\b(?:vs ?code|visual studio code)\b/i.test(text)
  if (hasCode) {
    const before = /^(?:in )?(?:vs ?code|visual studio code)(?: (?:mein|me|में))?\s*[, ]\s*([\s\S]+)$/i.exec(text)
    const after = /^([\s\S]+)\s+(?:in|में) (?:vs ?code|visual studio code)$/i.exec(text)
    const chain = /^open (?:vs ?code|visual studio code) (?:and then|and|then|aur) ([\s\S]+)$/i.exec(text)
    const project = (chain ?? before ?? after)?.[1]
    if (project && /\b(?:code|python|javascript|html|game|website|project|program|calculator|write|create|make|build|likho|leekho|banao|bnao)\b|\bprint\(|\`\`\`/i.test(project)) {
      return {kind: 'project', value: project.trim()}
    }
  }
  const clean = describe(text)
  const inspect = /^show controls in (.+)$/i.exec(clean)
  if (inspect) return {kind: 'controls', app: inspect[1]}
  const control = /^in (.+?) (?:click|press) (.+)$/i.exec(clean)
    ?? /^(.+?) (?:me|mein|में) (?:click|press) (.+)$/i.exec(clean)
  if (control) return {kind: 'controls', app: control[1], label: control[2]}
  const target = /^(?:open|launch|start) (.+?)(?: please)?$/i.exec(clean)?.[1]
    ?? /^(.+?) (?:kholo|khol do|kholna|open karo|चलाओ|खोलो|खोल दो|ओपन करो)$/i.exec(clean)?.[1]
  if (target) {
    const name = target.trim()
    const workspace = {
      'study': 'Study', 'study mode': 'Study', 'स्टडी': 'Study',
      'code': 'Code', 'code mode': 'Code', 'कोड': 'Code',
      'editor': 'Editor', 'code editor': 'Editor', 'एडिटर': 'Editor',
      'settings': 'Settings', 'saryu settings': 'Settings', 'सेटिंग्स': 'Settings',
      'history': 'History', 'chat history': 'History', 'हिस्ट्री': 'History',
    }[name.toLowerCase()]
    if (workspace) return {kind: 'workspace', value: workspace}
    const site = {
      youtube: 'https://www.youtube.com/', 'you tube': 'https://www.youtube.com/', 'यूट्यूब': 'https://www.youtube.com/',
      google: 'https://www.google.com/', 'गूगल': 'https://www.google.com/',
      github: 'https://github.com/',
    }[name.toLowerCase()]
    return site ? {kind: 'site', value: site, name} : {kind: 'open', value: name}
  }
  const web = /^(?:youtube|you tube)(?: (?:pe|par))? (?:search(?: for)? )?(.+?)(?: search karo)?$/i.exec(clean)
    ?? /^search(?: for)? (.+?) on (?:youtube|you tube)$/i.exec(clean)
  const query = web?.[1] ?? /^(?:search(?: google)?(?: for)?|google) (.+)$/i.exec(clean)?.[1]
    ?? /^(.+?) search karo$/i.exec(clean)?.[1]
  if (query) return {kind: 'search', value: query, youtube: !!web}
  const ask = /^(?:ask saryu|ask|saryu se pucho|सरयू से पूछो) (.+)$/i.exec(text)?.[1]
  if (ask) return {kind: 'draft', value: ask}
  return null
}

function projectSpec(request) {
  const type = /\b(?:python)\b|^\s*(?:print\(|def )/i.test(request) ? 'python'
    : /\b(?:html|game|website|web page|css)\b|^\s*</i.test(request) ? 'html'
    : /\b(?:javascript|js|node)\b/i.test(request) ? 'javascript' : 'python'
  const file = {python: 'main.py', html: 'index.html', javascript: 'main.js'}[type]
  const slug = (request.toLowerCase().match(/[a-z0-9]+/g) ?? []).slice(0, 5).join('-').slice(0, 45)
  return { request, type, file, folder: 'orbit-' + (slug || 'project') }
}

function extract(source) {
  const fenced = source.match(/^```[^\n]*\n([\s\S]+?)\n```/m)
  return (fenced?.[1] ?? source).trim()
}

function checkWeb(source, type) {
  try {
    if (type === 'javascript') new vm.Script(source)
    if (type === 'html') {
      if (!/<[a-z!][^>]*>/i.test(source)) return 'Missing HTML markup.'
      const scripts = [...source.matchAll(/<script\b[^>]*>([\s\S]*?)<\/script\s*>/gi)]
      if ((source.match(/<script\b/gi) ?? []).length !== scripts.length) return 'Unclosed script tag.'
      for (const [, script] of scripts) new vm.Script(script)
    }
    return ''
  } catch (error) {
    return error.message
  }
}

async function saveProject(root, spec, source, existing = false) {
  await fs.mkdir(root, {recursive: true})
  let folder = root
  if (!existing) {
    for (let i = 1; i <= 1000; i += 1) {
      folder = path.join(root, spec.folder + (i === 1 ? '' : '-' + i))
      try { await fs.mkdir(folder); break }
      catch (error) { if (error.code !== 'EEXIST' || i === 1000) throw error }
    }
  }
  const ext = path.extname(spec.file)
  for (let i = 1; i <= 1000; i += 1) {
    const file = path.join(folder, path.basename(spec.file, ext) + (i === 1 ? '' : '-' + i) + ext)
    try { await fs.writeFile(file, source + '\n', {flag: 'wx'}); return {file, folder} }
    catch (error) { if (error.code !== 'EEXIST' || i === 1000) throw error }
  }
}

module.exports = { parse, isConfirm: confirmWord, isCancel: cancelWord, projectSpec, extract, checkWeb, saveProject, examples }
