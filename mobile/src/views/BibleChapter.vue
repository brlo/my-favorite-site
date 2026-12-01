<script setup>
// Чтение главы
import { ref, shallowRef, computed, onMounted, onUnmounted, nextTick, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { App as CapApp } from '@capacitor/app'
import { t, uiLang } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { books, booksByCode, bibleInfo, hasAudio, bibleAudioUrl } from '../lib/manifest.js'
import { getChapter, installing } from '../lib/bible.js'
import { hasSkeleton, verseComments } from '../lib/materials.js'
import { localeForBib, bibFontClass, RTL_BIBS } from '../lib/config.js'
import { rubyfy } from '../lib/text.js'
import { jpBoxVerse, jpBoxBookName } from '../lib/jpbox.js'
import { formatVerse, formatVerseAddress, joinVerseGroups, nodeText, cleanText } from '../lib/quote.js'
import { appendToNote } from '../lib/notes.js'
import { prepareChatDraft } from '../lib/chat.js'
import { copyText } from '../lib/clipboard.js'
import { showToast } from '../lib/toast.js'
import { isOverlayOpen, setSelectionMode } from '../lib/overlay.js'
import { setVolumePaging, listenVolumeKeys, scrollByScreen } from '../lib/volume-keys.js'
import { tts, speakText, stopTts } from '../lib/tts.js'
import { player, playUrl, toggle } from '../lib/player.js'
import { chapterRoute, pageRoute } from '../router.js'
import { isHistoryRestore } from '../lib/scroll.js'
import { sendBibleReading } from '../lib/visit.js'
import StatusNote from '../components/StatusNote.vue'
import ActionSheet from '../components/ActionSheet.vue'
import ScrollBar from '../components/ScrollBar.vue'
import ReaderSheet from '../components/ReaderSheet.vue'
import CalqueToggle from '../components/CalqueToggle.vue'
import FuriganaToggle from '../components/FuriganaToggle.vue'
import TranslationDialog from '../components/TranslationDialog.vue'

const route = useRoute()
const router = useRouter()
const tr = route.params.tr
const book = route.params.book
const chapter = Number(route.params.chapter)
const verse = route.query.v ? Number(route.query.v) : null

const rows = ref([])
const comments = ref({})
const loading = ref(true)
const error = ref(null)
const picking = ref(false)

const info = computed(() => booksByCode.value[book])
const currentBible = computed(() => bibleInfo(tr))

// Манифест с токеном книги приходит чуть позже первого рендера
watch(() => info.value?.reading_token, (token) => {
  if (token) sendBibleReading(book, tr)
})
const isPsalm = book === 'ps'

// Сноски jp-box лежат в стихе JSON-строкой: {"1": "пояснение"}
function notesOf(raw) {
  if (!raw) return null
  try { return JSON.parse(raw) } catch { return null }
}

// кнопка 「正教」: калька и церковные названия книг — только у jp-box
const isOrthodox = computed(() => tr === 'jp-box' && settings.jpBoxOrthodox)

// Разметка перевода раскрывается при рендере: jp-box — калька (обычная или
// традиционная 「正教」), фуригана, сноски; jp-ni — только фуригана;
// остальные переводы показываются как есть.
const verses = computed(() => rows.value.map((v) => ({
  ...v,
  html: tr === 'jp-box'
    ? jpBoxVerse(v.text, notesOf(v.notes), { orthodox: isOrthodox.value })
    : tr === 'jp-ni' ? rubyfy(v.text) : v.text,
})))
// кнопка фуриганы — только там, где приложение само строит <ruby> и в главе есть что скрывать
const showFuriganaToggle = computed(() => (tr === 'jp-box' || tr === 'jp-ni') && rows.value.some((v) => String(v.text).includes('[')))
const isRtlContent = RTL_BIBS.includes(tr)
const title = computed(() => {
  const name = jpBoxBookName(info.value, isOrthodox.value) || book
  return `${name}, ${isPsalm ? t('psalm') : t('chapter')} ${chapter}`
})
const commentsLang = localeForBib(tr)
const audioUrl = computed(() => (hasAudio(tr, book, chapter) ? bibleAudioUrl(tr, book, chapter) : null))
const isThisPlaying = computed(() => player.url && player.url === audioUrl.value)

// соседние главы с переходом между книгами
function neighbour(dir) {
  const list = books.value
  const i = list.findIndex((b) => b.code === book)
  if (i < 0) return null
  if (dir < 0) {
    if (chapter > 1) return { book, chapter: chapter - 1 }
    const prev = list[i - 1]
    return prev ? { book: prev.code, chapter: prev.chapters } : null
  }
  if (chapter < list[i].chapters) return { book, chapter: chapter + 1 }
  const next = list[i + 1]
  return next ? { book: next.code, chapter: 1 } : null
}
const prev = computed(() => neighbour(-1))
const next = computed(() => neighbour(1))

async function load() {
  loading.value = true
  error.value = null
  try {
    rows.value = await getChapter(tr, book, chapter)
    if (!settings.readerHintDone) {
      settings.readerHintDone = true
      readerOpen.value = true
    }
    if (await hasSkeleton(commentsLang)) comments.value = await verseComments(commentsLang, book, chapter)
    settings.bible = tr
    settings.lastRead = { tr, book, chapter }
  } catch (e) {
    error.value = e
  } finally {
    loading.value = false
  }
  // стихи появляются только после loading = false
  if (verse && !error.value && !isHistoryRestore()) {
    await nextTick()
    document.getElementById(`v${verse}`)?.scrollIntoView({ block: 'center' })
  }
}

// Подсказка к сноске jp-box: на тап показываем рядом со звёздочкой,
// прижимая к краям экрана (как bib_notes_controller на сайте).
const tip = shallowRef(null)
const tipBox = ref(null)

function hideTip() {
  tip.value = null
}

function onTextClick(e) {
  const note = e.target.closest?.('.bib-note')
  if (note) return showNoteTip(note)

  const par = e.target.closest?.('p.verse[id]')
  const line = par ? Number(par.id.slice(1)) : null

  // В режиме выделения тап по стиху ставит/снимает галочку, ссылки не уводят
  if (selecting.value) {
    if (e.target.closest?.('a')) e.preventDefault()
    if (line) toggleLine(line)
    return
  }

  if (e.target.closest?.('a')) return
  if (line) openVerse(line)
}

function showNoteTip(note) {
  const text = note.dataset.tip
  if (!text) return
  if (tip.value?.note === note) return hideTip()
  tip.value = { note, text, left: 0, top: 0, placed: false }
  nextTick(placeTip)
}

function placeTip() {
  const box = tipBox.value
  const note = tip.value?.note
  if (!box || !note) return
  const margin = 8
  const r = note.getBoundingClientRect()
  const width = box.offsetWidth
  const height = box.offsetHeight
  let left = r.left + r.width / 2 - width / 2
  left = Math.min(Math.max(margin, left), window.innerWidth - width - margin)
  // сверху не помещается — показываем под звёздочкой
  let top = r.top - height - 10
  if (top < margin) top = r.bottom + 10
  top = Math.min(Math.max(margin, top), window.innerHeight - height - margin)
  tip.value = { ...tip.value, left: Math.round(left), top: Math.round(top), placed: true }
}

function onDocClick(e) {
  if (!e.target.closest?.('.bib-note')) hideTip()
}

// Стих в заметку: номер стиха открывает шторку «В заметку / В чат / Копировать».
// Ссылка ведёт на стих на сайте; перевод в подписи не указываем.
const verseSheet = ref(null)
const readerOpen = ref(false)
const selecting = ref(false)
const picked = ref([])

function startSelect(firstLine = null) {
  if (selecting.value) return
  hideTip()
  picked.value = firstLine ? [firstLine] : []
  selecting.value = true
  setSelectionMode(true)
}

function stopSelect() {
  if (!selecting.value) return
  selecting.value = false
  picked.value = []
  setSelectionMode(false)
}

function toggleLine(line) {
  const index = picked.value.indexOf(line)
  if (index >= 0) picked.value = picked.value.filter((item) => item !== line)
  else picked.value = [...picked.value, line]
}

function verseTextOf(line) {
  const par = document.getElementById(`v${line}`)
  const textEl = par?.querySelector('.verse-text')
  return textEl ? cleanText(nodeText(textEl)) : ''
}

function verseRanges(lines) {
  const sorted = [...lines].sort((a, b) => a - b)
  const groups = []
  for (const line of sorted) {
    const last = groups[groups.length - 1]
    if (last && line === last[last.length - 1] + 1) last.push(line)
    else groups.push([line])
  }
  return groups
}

// Текст и адрес выбранных стихов: диапазоны через дефис, адрес один на всю цитату.
function pickedPayload() {
  const lines = [...new Set(picked.value)].sort((a, b) => a - b).filter((line) => verseTextOf(line))
  if (!lines.length) return null

  const name = jpBoxBookName(info.value, isOrthodox.value, true) || book
  const groups = verseRanges(lines)
  const address = formatVerseAddress(name, chapter, groups)
  const text = joinVerseGroups(groups.map((group) => group.map(verseTextOf)))

  return {
    text: formatVerse(text, address),
    ref: address,
  }
}

async function copyPicked() {
  const payload = pickedPayload()
  if (!payload) return
  const ok = await copyText(payload.text)
  showToast(ok ? t('copied') : t('error'))
  if (ok) stopSelect()
}

async function notePicked() {
  const payload = pickedPayload()
  if (!payload) return
  const saved = await appendToNote(payload.text, { lang: localeForBib(tr), path: null, title: payload.ref })
  showToast(saved ? t('added_to_note') : t('error'))
  if (saved) stopSelect()
}
function runVerse(key) {
  const data = verseSheet.value
  verseSheet.value = null
  if (data) onVerseAction(key, data)
}

function chatPicked() {
  const payload = pickedPayload()
  if (!payload) return
  const slug = prepareChatDraft(payload.text)
  stopSelect()
  router.push(`/chat/${encodeURIComponent(slug)}`)
}

function openVerse(line) {
  const par = document.getElementById(`v${line}`)
  const textEl = par?.querySelector('.verse-text')
  const text = textEl ? nodeText(textEl) : ''
  if (!text.trim()) return

  const name = jpBoxBookName(info.value, isOrthodox.value, true) || book
  verseSheet.value = {
    line,
    text,
    ref: formatVerseAddress(name, chapter, [[line]]),
    preview: text.trim().slice(0, 240),
  }
}

async function onVerseAction(key, data) {
  if (!data) return

  if (key === 'select') {
    startSelect(data.line)
    return
  }

  const text = formatVerse(data.text, data.ref)

  if (key === 'note') {
    const saved = await appendToNote(text, { lang: localeForBib(tr), path: null, title: data.ref })
    showToast(saved ? t('added_to_note') : t('error'))
  } else if (key === 'chat') {
    const slug = prepareChatDraft(text)
    router.push(`/chat/${encodeURIComponent(slug)}`)
  } else if (key === 'copy') {
    const ok = await copyText(text)
    showToast(ok ? t('copied') : t('error'))
  }
}

// при переключении кальки стихи перерисовываются — старая подсказка уже не к месту
watch(() => settings.jpBoxOrthodox, hideTip)

let readingTimer = null

function startReading() {
  sendBibleReading(book, tr)
  clearInterval(readingTimer)
  readingTimer = setInterval(() => {
    if (!document.hidden) sendBibleReading(book, tr)
  }, 45_000)
}

function onVisibility() {
  if (document.hidden) sendBibleReading(book, tr, { leave: true })
  else sendBibleReading(book, tr)
}

onMounted(() => {
  load()
  startReading()
  document.addEventListener('visibilitychange', onVisibility)
  document.addEventListener('click', onDocClick)
  window.addEventListener('scroll', hideTip, { passive: true })
  window.addEventListener('resize', hideTip)
})

onUnmounted(() => {
  document.removeEventListener('visibilitychange', onVisibility)
  document.removeEventListener('click', onDocClick)
  window.removeEventListener('scroll', hideTip)
  window.removeEventListener('resize', hideTip)
  clearInterval(readingTimer)
  sendBibleReading(book, tr, { leave: true })
})

function chooseTr(code) {
  picking.value = false
  if (code === tr) return
  router.replace(chapterRoute(code, book, chapter, verse))
}

function go(target, autoplay = false) {
  if (!target) return
  if (autoplay) player.autoplay = `${tr}/${target.book}/${target.chapter}`
  router.push(chapterRoute(tr, target.book, target.chapter))
}

function listen() {
  stopTts()
  if (isThisPlaying.value) return toggle()
  playUrl(audioUrl.value, title.value, {
    // по окончании — следующая глава, если у неё есть аудио
    onEnded: () => {
      const n = next.value
      if (n && hasAudio(tr, n.book, n.chapter)) go(n, true)
    },
  })
}

// Чтение главы вслух: стихи, ссылки с пометкой «ссылка».
async function speakChapter() {
  if (tts.active) return stopTts()

  const root = document.querySelector('.page-pad .verses')
  if (!root) {
    showToast(t('error'))
    return
  }

  const result = await speakText({ root, lang: localeForBib(tr), title: title.value })
  if (result.ok || result.error === 'cancelled') return
  showToast(t(['unsupported', 'unavailable'].includes(result.error) ? 'tts_unavailable' : 'error'))
}

onMounted(() => {
  if (player.autoplay === `${tr}/${book}/${chapter}`) {
    player.autoplay = null
    if (audioUrl.value) listen()
  }
})

// Качельки громкости: листают экран, пока не играет аудио и не открыта шторка
let stopVolumeKeys = null
let selectBack = null

function syncVolumePaging() {
  setVolumePaging(settings.volumePaging && !player.playing && !player.loading && !tts.active)
}

watch(() => [settings.volumePaging, player.playing, player.loading, tts.active], syncVolumePaging)

onMounted(() => {
  stopVolumeKeys = listenVolumeKeys((direction) => {
    if (isOverlayOpen()) return
    if (player.playing || player.loading) return
    scrollByScreen(direction)
  })
  syncVolumePaging()
})

onUnmounted(() => {
  setVolumePaging(false)
  stopVolumeKeys?.()
  selectBack?.then((handle) => handle.remove()).catch(() => {})
  if (selecting.value) setSelectionMode(false)
  stopTts()
})

// «Назад» в режиме выделения снимает режим, а не уводит из главы.
watch(selecting, (on) => {
  if (on) {
    selectBack = CapApp.addListener('backButton', () => {
      if (isOverlayOpen()) return
      stopSelect()
    })
  } else {
    selectBack?.then((handle) => handle.remove()).catch(() => {})
    selectBack = null
  }
})

// перелистывание свайпом
let touch = null
function onTouchStart(e) {
  const p = e.changedTouches[0]
  touch = { x: p.clientX, y: p.clientY, t: Date.now() }
}
function onTouchEnd(e) {
  if (!touch) return
  const p = e.changedTouches[0]
  const dx = p.clientX - touch.x
  const dy = p.clientY - touch.y
  if (Date.now() - touch.t < 600 && Math.abs(dx) > 90 && Math.abs(dy) < 50) go(dx < 0 ? next.value : prev.value)
  touch = null
}
</script>

<template>
  <div class="page-pad" @touchstart.passive="onTouchStart" @touchend.passive="onTouchEnd">
    <header class="top-bar">
      <router-link class="chapter-title" :to="{ name: 'bible', params: { tr }, query: { book } }">
        {{ title }} ▾
      </router-link>
      <button type="button" class="tr-picker compact" @click="picking = true">
        <span class="tr-picker-text">
          <span class="tr-picker-name">{{ currentBible?.title || tr }}</span>
        </span>
        <span class="tr-picker-arrow" aria-hidden="true">▾</span>
      </button>
      <button type="button" class="icon-btn reader-btn" :aria-label="t('reader_settings')" @click="readerOpen = true">Aa</button>
    </header>

    <div v-if="tr === 'jp-box' || showFuriganaToggle" class="chapter-tools">
      <CalqueToggle v-if="tr === 'jp-box'" />
      <FuriganaToggle v-if="showFuriganaToggle" />
    </div>

    <div class="listen-row">
      <button v-if="audioUrl" class="btn listen-btn" @click="listen">
        {{ isThisPlaying && player.playing ? '❚❚' : '▶' }} {{ t('listen') }}
      </button>
      <button v-if="!audioUrl" class="btn listen-btn" :disabled="tts.checking" @click="speakChapter">
        {{ tts.checking ? '…' : tts.active ? '■' : '🔊' }} {{ tts.active ? t('stop') : t('read_aloud') }}
      </button>
    </div>


    <StatusNote :error="error" :loading="loading" :progress="installing[tr]" @retry="load" />

    <article
      v-if="!loading && !error"
      class="verses"
      :class="[bibFontClass(tr), { 'no-furigana': settings.furiganaOff }]"
      :dir="isRtlContent ? 'rtl' : 'ltr'"
      :style="{ fontSize: 'var(--text-size)' }"
      @click="onTextClick"
    >
      <template v-for="v in verses" :key="v.line">
        <p v-if="v.line === 0" class="zero-verse" v-html="v.html"></p>
        <p v-else :id="`v${v.line}`" class="verse" :class="{ selected: v.line === verse, picked: selecting && picked.includes(v.line) }">
          <span v-if="selecting" class="verse-check" aria-hidden="true">{{ picked.includes(v.line) ? '✓' : '' }}</span>
          <span class="verse-num">{{ v.line }}</span>
          <span class="verse-text" v-html="v.html"></span>
          <router-link v-if="comments[v.line]" class="bib-comment" :to="pageRoute(commentsLang, comments[v.line])">{{ t('comment') }}</router-link>
        </p>
      </template>
    </article>

    <div
      v-if="tip"
      ref="tipBox"
      class="bib-note-tip"
      role="tooltip"
      :style="{ left: `${tip.left}px`, top: `${tip.top}px`, visibility: tip.placed ? 'visible' : 'hidden' }"
    >{{ tip.text }}</div>

    <div v-if="!loading" class="prev-next">
      <button class="btn" :disabled="!prev" @click="go(prev)">{{ isRtlContent ? '→' : '←' }} {{ prev ? `${jpBoxBookName(booksByCode[prev.book], isOrthodox, true)} ${prev.chapter}` : '' }}</button>
      <button class="btn" :disabled="!next" @click="go(next)">{{ next ? `${jpBoxBookName(booksByCode[next.book], isOrthodox, true)} ${next.chapter}` : '' }} {{ isRtlContent ? '←' : '→' }}</button>
    </div>

    <TranslationDialog
      v-if="picking"
      :model-value="tr"
      @choose="chooseTr"
      @close="picking = false"
    />

    <ActionSheet
      v-if="verseSheet"
      :preview="verseSheet.preview"
      @close="verseSheet = null"
    >
      <template #actions>
        <div class="sheet-action-row">
          <button type="button" class="sheet-action primary" @click="runVerse('note')">{{ t('add_to_note') }}</button>
          <button type="button" class="sheet-action" @click="runVerse('chat')">{{ t('to_chat') }}</button>
        </div>
        <button type="button" class="sheet-action" @click="runVerse('copy')">{{ t('copy') }}</button>
        <button type="button" class="sheet-action" @click="runVerse('select')">{{ t('select_more') }}</button>
      </template>
    </ActionSheet>

    <div v-if="selecting" class="select-bar">
      <span class="select-count">{{ t('selected') }}: {{ picked.length }}</span>
      <button type="button" class="btn small" :disabled="!picked.length" @click="copyPicked">{{ t('copy') }}</button>
      <button type="button" class="btn small" :disabled="!picked.length" @click="notePicked">{{ t('add_to_note') }}</button>
      <button type="button" class="btn small" :disabled="!picked.length" @click="chatPicked">{{ t('to_chat') }}</button>
      <button type="button" class="btn small" @click="stopSelect">{{ t('done') }}</button>
    </div>

    <ReaderSheet v-if="readerOpen" @close="readerOpen = false" />
    <ScrollBar />
  </div>
</template>
