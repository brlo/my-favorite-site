// Синтез речи для статьи или главы: нативный TTS, очередь из кусков текста,
// объявления «Цитата» / «Конец цитаты» / «ссылка».
// Все куски ставятся в нативную очередь сразу, поэтому чтение не зависит
// от того, успевает ли WebView обрабатывать ответы при выключенном экране.
import { reactive } from 'vue'
import { Capacitor } from '@capacitor/core'
import { TextToSpeech, QueueStrategy } from '@capacitor-community/text-to-speech'
import { stop as stopAudio } from './player.js'
import { phrasesFor, tagFor } from './tts-phrases.js'

export const tts = reactive({
  active: false,
  playing: false,
  title: '',
})

const MAX_CHUNK = 2600
const SKIP_TAGS = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'RT', 'RP', 'BUTTON'])
const SKIP_CLASSES = ['verse-num', 'verse-check', 'bib-comment', 'bib-note', 'foot-ref']
const BLOCK_TAGS = new Set(['H1', 'H2', 'H3', 'H4', 'H5', 'H6', 'P', 'LI', 'TD', 'TH'])

let generation = 0

function clean(text) {
  return String(text || '').replace(/[\s\u00A0]+/g, ' ').trim()
}

function rubyBase(node) {
  return clean(
    Array.from(node.childNodes)
      .filter((child) => !(child.nodeType === 1 && ['RT', 'RP'].includes(child.tagName)))
      .map((child) => child.textContent || '')
      .join(''),
  )
}

function shouldSkip(node) {
  if (SKIP_TAGS.has(node.tagName)) return true
  return SKIP_CLASSES.some((name) => node.classList?.contains(name))
}

// Речь одного абзаца: текст, ссылка проговаривается с пометкой «ссылка».
function blockSpeech(node, phrases) {
  let out = ''
  for (const child of node.childNodes) {
    if (child.nodeType === 3) {
      out += child.nodeValue
      continue
    }
    if (child.nodeType !== 1 || shouldSkip(child)) continue

    const tag = child.tagName
    if (tag === 'BR') {
      out += ' '
    } else if (tag === 'RUBY') {
      out += rubyBase(child)
    } else if (tag === 'IMG') {
      if (child.alt) out += ` ${child.alt} `
    } else if (tag === 'A') {
      const text = blockSpeech(child, phrases)
      if (text) out += ` ${text} ${phrases.link}. `
    } else {
      out += blockSpeech(child, phrases)
    }
  }
  return clean(out)
}

// Последовательность кусков: цитата открывается и закрывается словами.
function collectSegments(root, phrases) {
  const segments = []

  const walk = (parent) => {
    for (const child of parent.children) {
      if (child.tagName === 'BLOCKQUOTE') {
        const before = segments.length
        segments.push(phrases.quoteStart)
        walk(child)
        if (segments.length > before + 1) segments.push(phrases.quoteEnd)
        else segments.pop()
        continue
      }

      if (BLOCK_TAGS.has(child.tagName)) {
        const text = blockSpeech(child, phrases)
        if (text) segments.push(text)
        continue
      }

      walk(child)
    }
  }

  walk(root)
  return segments
}

function splitLongText(text) {
  const parts = text.match(/[^.!?…]+[.!?…]+["'»”]?\s*|[^.!?…]+$/g) || [text]
  const pieces = []
  let buffer = ''

  const flush = () => {
    if (buffer) pieces.push(buffer)
    buffer = ''
  }

  for (const part of parts) {
    if (part.length > MAX_CHUNK) {
      flush()
      // совсем без знаков препинания — режем по словам
      let rest = part
      while (rest.length > MAX_CHUNK) {
        let cut = rest.lastIndexOf(' ', MAX_CHUNK)
        if (cut < MAX_CHUNK / 2) cut = MAX_CHUNK
        pieces.push(rest.slice(0, cut).trim())
        rest = rest.slice(cut).trim()
      }
      buffer = rest
      continue
    }
    if (buffer && buffer.length + part.length + 1 > MAX_CHUNK) flush()
    buffer += (buffer ? ' ' : '') + part
  }
  flush()
  return pieces
}

// Открытая функция для теста: собирает куски не длиннее MAX_CHUNK.
export function chunkSegments(segments) {
  const chunks = []
  let current = ''

  const flush = () => {
    const value = current.trim()
    if (value) chunks.push(value)
    current = ''
  }

  for (const segment of segments) {
    for (const piece of splitLongText(segment)) {
      if (current && current.length + piece.length + 1 > MAX_CHUNK) flush()
      current += (current ? ' ' : '') + piece
    }
  }
  flush()
  return chunks
}

function isNative() {
  return Capacitor.isNativePlatform()
}

async function isLanguageSupported(lang) {
  if (!isNative()) return false
  // движок синтеза инициализируется не мгновенно после старта приложения
  for (let attempt = 0; attempt < 3; attempt += 1) {
    try {
      const { supported } = await TextToSpeech.isLanguageSupported({ lang })
      if (supported) return true
    } catch {}
    await new Promise((resolve) => setTimeout(resolve, 350))
  }
  return false
}

export async function stopTts() {
  generation += 1
  if (tts.active && isNative()) {
    try {
      await TextToSpeech.stop()
    } catch {}
  }
  tts.active = false
  tts.playing = false
  tts.title = ''
}

// root — элемент статьи/главы; lang — язык текста; title — что читаем.
export async function speakText({ root, lang, title = '', rate = 1 }) {
  if (!root) return { ok: false, error: 'empty' }

  await stopTts()

  const tag = tagFor(lang)
  const supported = await isLanguageSupported(tag)
  if (!supported) return { ok: false, error: 'unsupported' }

  const chunks = chunkSegments(collectSegments(root, phrasesFor(lang)))
  if (!chunks.length) return { ok: false, error: 'empty' }

  stopAudio()

  const current = generation
  tts.active = true
  tts.playing = true
  tts.title = title

  try {
    const calls = chunks.map((text, index) => TextToSpeech.speak({
      text,
      lang: tag,
      rate: Math.min(2, Math.max(0.5, Number(rate) || 1)),
      queueStrategy: index === 0 ? QueueStrategy.Flush : QueueStrategy.Add,
    }))

    Promise.allSettled(calls).then(() => {
      if (current !== generation) return
      tts.active = false
      tts.playing = false
      tts.title = ''
    })
  } catch (error) {
    tts.active = false
    tts.playing = false
    return { ok: false, error: 'failed' }
  }

  return { ok: true, chunks: chunks.length }
}
