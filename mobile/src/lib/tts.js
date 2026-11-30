// Синтез речи для статьи или главы: нативный TTS, очередь из кусков текста,
// объявления «Цитата» / «Конец цитаты» / «ссылка».
// Все куски ставятся в нативную очередь сразу, поэтому чтение не зависит
// от того, успевает ли WebView обрабатывать ответы при выключенном экране.
import { reactive } from 'vue'
import { Capacitor } from '@capacitor/core'
import { TextToSpeech, QueueStrategy } from '@capacitor-community/text-to-speech'
import { stop as stopAudio } from './player.js'
import { phrasesFor, tagFor } from './tts-phrases.js'
import { chunkSegments } from './tts-chunks.js'

export const tts = reactive({
  active: false,
  playing: false,
  checking: false,
  title: '',
})

function isNative() {
  return Capacitor.isNativePlatform()
}

function withTimeout(promise, ms) {
  return Promise.race([
    promise,
    new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), ms)),
  ])
}

async function isLanguageSupported(lang) {
  if (!isNative()) return false
  // движок синтеза инициализируется не мгновенно; ответ нативного вызова
  // тоже не должен подвешивать кнопку навсегда
  for (let attempt = 0; attempt < 2; attempt += 1) {
    try {
      const { supported } = await withTimeout(TextToSpeech.isLanguageSupported({ lang }), 1800)
      if (supported) return true
    } catch {}
    await new Promise((resolve) => setTimeout(resolve, 250))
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
  tts.checking = false
  tts.title = ''
}

// root — элемент статьи/главы; lang — язык текста; title — что читаем.
export async function speakText({ root, lang, title = '', rate = 1 }) {
  if (!root) return { ok: false, error: 'empty' }

  await stopTts()
  const token = generation
  tts.checking = true

  try {
    // Tag с регионом может быть не поддержан конкретным движком — пробуем
    // и базовый язык (ru-RU -> ru, zh-CN -> zh).
    const primary = tagFor(lang)
    const candidates = [...new Set([primary, primary.split('-')[0]])]
    let tag = null
    for (const candidate of candidates) {
      if (await isLanguageSupported(candidate)) {
        tag = candidate
        break
      }
    }
    if (token !== generation) return { ok: false, error: 'cancelled' }
    if (!tag) return { ok: false, error: 'unsupported' }

    const chunks = chunkSegments(collectSegments(root, phrasesFor(lang)))
    if (!chunks.length) return { ok: false, error: 'empty' }

    // старую очередь снимаем целиком, все куски ставим только как Add:
    // порядок вызовов моста не может «перебить» первый кусок.
    if (isNative()) {
      try {
        await TextToSpeech.stop()
      } catch {}
    }
    if (token !== generation) return { ok: false, error: 'cancelled' }

    stopAudio()

    tts.active = true
    tts.playing = true
    tts.title = title

    const calls = chunks.map((text) => TextToSpeech.speak({
      text,
      lang: tag,
      rate: Math.min(2, Math.max(0.5, Number(rate) || 1)),
      queueStrategy: QueueStrategy.Add,
    }))

    Promise.allSettled(calls).then(() => {
      if (token !== generation) return
      tts.active = false
      tts.playing = false
      tts.title = ''
    })

    return { ok: true, chunks: chunks.length }
  } catch (error) {
    console.warn('TTS:', error)
    tts.active = false
    tts.playing = false
    tts.title = ''
    return { ok: false, error: 'failed' }
  } finally {
    tts.checking = false
  }
}
