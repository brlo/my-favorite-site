// Синтез речи для статьи или главы: нативный мост AndroidTts (MainActivity),
// объявления «Цитата» / «Конец цитаты» / «ссылка».
// Все куски уходят в нативную очередь сразу, поэтому чтение не зависит
// от того, успевает ли WebView обрабатывать ответы при выключенном экране.
import { reactive } from 'vue'
import { Capacitor } from '@capacitor/core'
import { stop as stopAudio } from './player.js'
import { phrasesFor, tagFor } from './tts-phrases.js'
import { chunkSegments } from './tts-chunks.js'
import { t } from './i18n.js'
import { showToast } from './toast.js'

export const tts = reactive({
  active: false,
  playing: false,
  checking: false,
  title: '',
})

const SKIP_TAGS = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'RT', 'RP', 'BUTTON'])
const SKIP_CLASSES = ['verse-num', 'verse-check', 'bib-comment', 'bib-note', 'foot-ref']
const BLOCK_TAGS = new Set(['H1', 'H2', 'H3', 'H4', 'H5', 'H6', 'P', 'LI', 'TD', 'TH'])

// Ошибки от старой очереди после остановки не должны показывать тост.
let mutedUntil = 0

function reset() {
  tts.active = false
  tts.playing = false
  tts.checking = false
  tts.title = ''
}

if (typeof window !== 'undefined') {
  window.__onTtsEnded = () => reset()
  window.__onTtsError = (code) => {
    if (Date.now() < mutedUntil) return
    try {
      window.AndroidTts?.stop()
    } catch {}
    reset()
    showToast(code === 'unavailable' || code === 'unsupported' ? t('tts_unavailable') : t('error'))
  }
}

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

export async function stopTts() {
  mutedUntil = Date.now() + 600
  try {
    window.AndroidTts?.stop()
  } catch {}
  reset()
}

// root — элемент статьи/главы; lang — язык текста; title — что читаем.
export async function speakText({ root, lang, title = '', rate = 1 }) {
  if (!root) return { ok: false, error: 'empty' }

  await stopTts()

  if (!Capacitor.isNativePlatform()) return { ok: false, error: 'unavailable' }
  const bridge = typeof window !== 'undefined' ? window.AndroidTts : null
  if (!bridge) return { ok: false, error: 'unavailable' }

  const status = bridge.status?.() || 'loading'
  if (status === 'unavailable') return { ok: false, error: 'unavailable' }

  const chunks = chunkSegments(collectSegments(root, phrasesFor(lang)))
  if (!chunks.length) return { ok: false, error: 'empty' }

  stopAudio()

  let started = false
  try {
    started = !!bridge.speakAll(
      JSON.stringify(chunks),
      tagFor(lang),
      Math.min(2, Math.max(0.5, Number(rate) || 1)),
    )
  } catch {
    started = false
  }
  if (!started) return { ok: false, error: 'unsupported' }

  tts.active = true
  tts.playing = true
  tts.title = title
  return { ok: true, chunks: chunks.length }
}
