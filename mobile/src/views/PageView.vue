<script setup>
// Страница материалов: хлебные крошки, меню-дерево, текст, похожие материалы
import { ref, computed, onMounted, onUnmounted, nextTick, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { t } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { online } from '../lib/net.js'
import { query } from '../lib/db.js'
import { manifest, resUrl } from '../lib/manifest.js'
import {
  ensureSkeleton, syncSkeleton, getPageByPath, rootPage, topPages, getBody, menuTree, siblings, ancestors,
  sectionPages, missingBodies, downloadBodiesBatched, pageTags, PAGE_TYPE_LIST,
} from '../lib/materials.js'
import { localSrc, cacheFile } from '../lib/files.js'
import { norm, formatBytes } from '../lib/text.js'
import { RTL_LANGS } from '../lib/config.js'
import { player, playUrl, toggle } from '../lib/player.js'
import { pageRoute, openHref } from '../router.js'
import { isHistoryRestore } from '../lib/scroll.js'
import { markVisit, sendReading } from '../lib/visit.js'
import { overlayStyle, overlayTextColor, overlayTitleClass } from '../lib/cover.js'
import StatusNote from '../components/StatusNote.vue'
import MenuTree from '../components/MenuTree.vue'
import HtmlContent from '../components/HtmlContent.vue'
import ActionSheet from '../components/ActionSheet.vue'
import ScrollBar from '../components/ScrollBar.vue'
import ReaderSheet from '../components/ReaderSheet.vue'
import { quoteFromElement, formatQuote, nodeText, cleanText } from '../lib/quote.js'
import { prepareChatDraft } from '../lib/chat.js'
import { appendToNote } from '../lib/notes.js'
import { copyText } from '../lib/clipboard.js'
import { showToast } from '../lib/toast.js'
import { isOverlayOpen } from '../lib/overlay.js'
import { setVolumePaging, listenVolumeKeys, scrollByScreen } from '../lib/volume-keys.js'
import { tts, speakText, stopTts } from '../lib/tts.js'
import ReactionBar from '../components/ReactionBar.vue'

const route = useRoute()
const router = useRouter()
const lang = route.params.lang
const path = route.params.path || null

const page = ref(null)
const body = ref(null)
const bodyError = ref(null)
const bodyLoading = ref(false)
const crumbs = ref([])
const tree = ref([])
const sibs = ref(null)
const tops = ref([])
const icons = ref({})
const downloaded = ref(new Set())
const cover = ref(null)
const loading = ref(true)
const error = ref(null)
const notFound = ref(false)
const filter = ref('')
const showSiblings = ref(false)
const content = ref(null)
const tags = ref([])
const tocEl = ref(null)
const tocTall = ref(false)
const tocOpen = ref(false)
const TOC_COLLAPSE_HEIGHT = 900

// скачивание раздела
const section = ref(null) // {pages, missing, size}
const sectionProgress = ref(null)
let abort = null
let readingTimer = null

const isList = computed(() => page.value?.page_type === PAGE_TYPE_LIST)

// Цитата статьи: тап открывает шторку «В заметку / В чат / Копировать»
const quoteSheet = ref(null)
const readerOpen = ref(false)
const sheetPreview = computed(() => (quoteSheet.value?.text || '').slice(0, 240))

function onQuote(blockquote) {
  const data = quoteFromElement(blockquote)
  if (data.text) quoteSheet.value = data
}

// Строка из списка библейских цитат на странице — тоже цитата: в заметку
// без источника (источник здесь — сама статья, её помнит origin заметки).
function onVerseLine(e) {
  if (e.target.closest?.('a')) return
  const line = e.target.closest?.('p.verse')
  const textEl = line?.querySelector('.verse-text')
  if (!textEl) return
  const text = cleanText(nodeText(textEl))
  if (text) quoteSheet.value = { text, source: null }
}

function runQuote(key) {
  const data = quoteSheet.value
  quoteSheet.value = null
  if (data) onSheetAction(key, data)
}

async function onSheetAction(key, data) {
  if (!data) return
  const text = formatQuote(data.text, data.source)

  if (key === 'note') {
    const saved = await appendToNote(text, {
      lang,
      path: page.value?.path || null,
      title: page.value?.title || null,
    })
    showToast(saved ? t('added_to_note') : t('error'))
  } else if (key === 'chat') {
    const slug = prepareChatDraft(text)
    router.push(`/chat/${encodeURIComponent(slug)}`)
  } else if (key === 'copy') {
    const ok = await copyText(text)
    showToast(ok ? t('copied') : t('error'))
  }
}
const isArticle = computed(() => page.value?.page_type === 1)
const rtl = RTL_LANGS.includes(lang)
const contentDir = computed(() => (rtl ? 'rtl' : 'ltr'))
const audioUrl = computed(() => (page.value?.audio ? resUrl(page.value.audio) : null))
// «Читать вслух» только там, где нет записанного аудио и нет меню-списка
// (например, меню авторов в библиотеке отцов). У статьи с оглавлением
// кнопка есть: перед чтением спрашиваем, с какого h2-раздела начать.
const canReadAloud = computed(() => (
  !audioUrl.value
  && !isList.value
  && !tree.value?.length
  && !!(body.value?.body || body.value?.verses)
))
// Для статьи с заголовками h2 перед чтением спрашиваем, с какого раздела начать.
const ttsSections = computed(() => (body.value?.body_menu || []).filter(([tag]) => tag === 'h2'))
const ttsPicker = ref(false)
const ttsActions = computed(() => [
  { key: 'start', label: t('from_start') },
  ...ttsSections.value.map(([, anchor, text]) => ({ key: anchor, label: text }))
])
const isThisPlaying = computed(() => player.url && player.url === audioUrl.value)
const langsList = computed(() => Object.entries(manifest.value?.page_langs || {}).sort((a, b) => b[1] - a[1]))
const hasOverlay = computed(() => !!cover.value && !!page.value?.cover_overlay_bg)
const parentCrumb = computed(() => crumbs.value[crumbs.value.length - 1] || null)

function startReading() {
  clearInterval(readingTimer)
  if (!isArticle.value) return
  sendReading(page.value)
  readingTimer = setInterval(() => {
    if (!document.hidden) sendReading(page.value)
  }, 45_000)
}

function stopReading(leave = false) {
  clearInterval(readingTimer)
  readingTimer = null
  if (leave && isArticle.value) sendReading(page.value, { leave: true })
}

function onVisibility() {
  if (!isArticle.value) return
  if (document.hidden) sendReading(page.value, { leave: true })
  else sendReading(page.value)
}

async function measureToc() {
  await nextTick()
  const el = tocEl.value
  tocTall.value = !!el && el.scrollHeight > TOC_COLLAPSE_HEIGHT
  if (!tocTall.value) tocOpen.value = false
}

function toggleToc() {
  tocOpen.value = !tocOpen.value
}

async function findPage() {
  if (!path) return rootPage(lang)
  let p = await getPageByPath(lang, path)
  // страницы может не быть в скелете, если её только что добавили — досинхронизируемся
  if (!p && online.value) {
    await syncSkeleton(lang)
    p = await getPageByPath(lang, path)
  }
  return p
}

async function load() {
  loading.value = true
  error.value = null
  notFound.value = false
  stopReading()
  tags.value = []
  tocTall.value = false
  tocOpen.value = false
  try {
    await ensureSkeleton(lang)
    settings.pagesLang = lang
    page.value = await findPage()
    if (!page.value) {
      if (!path) tops.value = await topPages(lang)
      else notFound.value = true
      return
    }
    settings.lastPage = { lang, path: page.value.path }
    crumbs.value = await ancestors(page.value)
    tags.value = await pageTags(page.value.id)
    markVisit(page.value)
    startReading()
    if (isList.value) {
      tree.value = await menuTree(page.value.id)
      icons.value = Object.fromEntries(
        (await query('SELECT path_low, icon FROM pages WHERE lang = ? AND icon IS NOT NULL', [lang])).map((r) => [r.path_low, resUrl(r.icon)])
      )
      await refreshDownloaded()
      prepareSection()
    } else {
      sibs.value = await siblings(page.value)
    }
    loadCover()
    loading.value = false
    await loadBody()
  } catch (e) {
    error.value = e
  } finally {
    loading.value = false
  }
}

async function loadBody() {
  bodyError.value = null
  bodyLoading.value = true
  try {
    body.value = await getBody(page.value)
    await measureToc()
    if (!settings.readerHintDone) {
      settings.readerHintDone = true
      readerOpen.value = true
    }
    if (route.hash && !isHistoryRestore()) {
      await nextTick()
      content.value?.scrollToAnchor(decodeURIComponent(route.hash.slice(1)))
    }
  } catch (e) {
    bodyError.value = e
  } finally {
    bodyLoading.value = false
  }
}

async function loadCover() {
  const url = resUrl(page.value.cover)
  if (!url) return
  cover.value = (await localSrc(url)) || (online.value ? url : null)
  if (online.value) cacheFile(url, 'images').catch(() => {})
}

async function refreshDownloaded() {
  const rows = await query('SELECT p.path_low FROM page_bodies b JOIN pages p ON p.id = b.id WHERE p.lang = ?', [lang])
  downloaded.value = new Set(rows.map((r) => r.path_low))
}

async function prepareSection() {
  const pages = await sectionPages(page.value)
  const missing = await missingBodies(pages)
  section.value = { pages: pages.length, missing, size: missing.reduce((s, p) => s + (p.body_size || 0), 0) }
}

async function downloadSection() {
  if (!section.value?.missing.length) return
  abort = new AbortController()
  sectionProgress.value = { done: 0, total: section.value.missing.length }
  try {
    await downloadBodiesBatched(lang, section.value.missing, (done, total) => {
      sectionProgress.value = { done, total }
    }, abort.signal)
  } catch (e) {
    error.value = e
  } finally {
    sectionProgress.value = null
    abort = null
    await refreshDownloaded()
    await prepareSection()
  }
}

function cancelSection() {
  abort?.abort()
}

// фильтр меню по названию
const filteredTree = computed(() => {
  const q = norm(filter.value)
  if (!q) return tree.value
  const walk = (items) => items
    .map((m) => {
      if (m.childs.length) {
        const childs = walk(m.childs)
        return childs.length || norm(m.title).includes(q) ? { ...m, childs: childs.length ? childs : m.childs } : null
      }
      return norm(m.title).includes(q) ? m : null
    })
    .filter(Boolean)
  return walk(tree.value)
})

// кнопки-переключатели под заголовком (page.links: [[название, path], ...])
function openLink(v) {
  if (/^https?:\/\//.test(v)) return openHref(v, { lang })
  router.push(pageRoute(lang, v.replace(/^\/+/, '')))
}

function listen() {
  stopTts()
  if (isThisPlaying.value) return toggle()
  playUrl(audioUrl.value, page.value.title)
}

// Чтение вслух: синтезатор объявляет цитаты и ссылки.
function onTtsButton() {
  if (tts.active) return stopTts()
  if (ttsSections.value.length) {
    ttsPicker.value = true
    return
  }
  speakPage()
}

async function onTtsSection(key) {
  ttsPicker.value = false
  await speakPage(key === 'start' ? null : key)
}

async function speakPage(anchor = null) {
  const root = document.querySelector('.page-pad .article, .page-pad .verses')
  if (!root) {
    showToast(t('error'))
    return
  }

  let target = root
  if (anchor) {
    const start = document.getElementById(anchor)
    if (start && root.contains(start)) {
      // Читаем с выбранного h2 до конца статьи, сохраняя вложенную разметку.
      const range = document.createRange()
      range.setStartBefore(start)
      range.setEnd(root, root.childNodes.length)
      const clone = document.createElement('div')
      clone.appendChild(range.cloneContents())
      target = clone
    }
  }

  const result = await speakText({ root: target, lang, title: page.value?.title || '' })
  if (result.ok || result.error === 'cancelled') return
  showToast(t(['unsupported', 'unavailable'].includes(result.error) ? 'tts_unavailable' : 'error'))
}

function changeLang(e) {
  router.push({ name: 'page', params: { lang: e.target.value } })
}

watch(() => settings.fontSize, measureToc)

// Качельки громкости: листают экран, пока не играет аудио и не открыта шторка
let stopVolumeKeys = null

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

onMounted(() => {
  load()
  document.addEventListener('visibilitychange', onVisibility)
  window.addEventListener('resize', measureToc)
})

onUnmounted(() => {
  document.removeEventListener('visibilitychange', onVisibility)
  window.removeEventListener('resize', measureToc)
  stopReading(true)
  setVolumePaging(false)
  stopVolumeKeys?.()
  stopTts()
})
</script>

<template>
  <div class="page-pad">
    <header class="top-bar">
      <h1 v-if="!path">{{ t('materials') }}</h1>
      <select v-if="!path && langsList.length" class="tr-select small" :value="lang" @change="changeLang">
        <option v-for="[l, cnt] in langsList" :key="l" :value="l">{{ l }} ({{ cnt }})</option>
      </select>
      <router-link v-if="!path" class="btn small" :to="{ name: 'news' }">{{ t('news') }}</router-link>
      <button type="button" class="icon-btn reader-btn" :aria-label="t('reader_settings')" @click="readerOpen = true">Aa</button>
    </header>

    <StatusNote :error="error" :loading="loading" @retry="load" />
    <div v-if="notFound" class="note">{{ t('page_not_found') }}</div>

    <!-- нет корневой страницы-списка: показываем страницы верхнего уровня -->
    <div v-if="!loading && !page && tops.length" class="menu-tree" :dir="contentDir">
      <div class="items">
        <div v-for="p in tops" :key="p.id" class="menu-unit">
          <router-link :to="pageRoute(lang, p.path)"><span>{{ p.title }}</span></router-link>
        </div>
      </div>
    </div>

    <template v-if="page && !loading">
      <nav v-if="crumbs.length && page.is_show_parent" class="crumbs" :dir="contentDir">
        <template v-for="(c, i) in crumbs" :key="c.id">
          <router-link :to="pageRoute(lang, c.path)">{{ c.title }}</router-link>
          <span v-if="i < crumbs.length - 1"> {{ rtl ? '‹' : '›' }} </span>
        </template>
      </nav>

      <div v-if="hasOverlay" class="cover-wrap" :dir="contentDir">
        <img :src="cover" class="cover-img" :alt="page.title" />
        <div class="cover-overlay" :style="overlayStyle(page.cover_overlay_bg)">
          <div class="cover-overlay-caption" :class="overlayTitleClass(page.title)"
               :style="{ color: overlayTextColor(page.cover_overlay_text) }">
            <div v-if="page.is_show_parent && parentCrumb" class="cover-overlay-parent">
              <router-link :to="pageRoute(lang, parentCrumb.path)">{{ parentCrumb.title }}</router-link>
            </div>
            <h1 class="cover-title">{{ page.title }}</h1>
          </div>
        </div>
      </div>
      <img v-else-if="cover" :src="cover" class="cover" alt="" />

      <h1 v-if="path && !hasOverlay" class="page-title" :dir="contentDir">{{ page.title }}</h1>
      <div v-if="page.title_sub" class="title-sub" :dir="contentDir">{{ page.title_sub }}</div>

      <nav v-if="page.links" class="tabs" :dir="contentDir">
        <template v-for="([k, v], i) in page.links" :key="i">
          <button v-if="v" type="button" class="tab" @click="openLink(v)">{{ k }}</button>
          <span v-else class="tab active">{{ k }}</span>
        </template>
      </nav>

      <div v-if="audioUrl || canReadAloud" class="listen-row">
        <button v-if="audioUrl" class="btn listen-btn" @click="listen">
          {{ isThisPlaying && player.playing ? '❚❚' : '▶' }} {{ t('listen') }}
        </button>
        <button v-if="canReadAloud" class="btn listen-btn" :disabled="tts.checking" @click="onTtsButton">
          {{ tts.checking ? '…' : tts.active ? '■' : '🔊' }} {{ tts.active ? t('stop') : t('read_aloud') }}
        </button>
      </div>

      <!-- страница-список: меню -->
      <template v-if="isList">
        <HtmlContent v-if="body?.lead" :html="body.lead" :lang="lang" class="page-lead" :dir="contentDir" @quote="onQuote" />

        <div v-if="section && section.pages > 1" class="section-dl">
          <template v-if="sectionProgress">
            {{ t('downloading') }} {{ sectionProgress.done }} / {{ sectionProgress.total }}
            <button class="btn small" @click="cancelSection">{{ t('cancel') }}</button>
          </template>
          <button v-else-if="section.missing.length" class="btn" :disabled="!online" @click="downloadSection">
            ⬇ {{ t('download_section') }} ({{ section.missing.length }} {{ t('section_pages') }}, ~{{ formatBytes(section.size) }})
          </button>
          <span v-else class="muted">✓ {{ t('section_downloaded') }}</span>
        </div>

        <input v-model="filter" class="filter-input" type="search" :placeholder="t('filter_menu')" />
        <div class="menu-tree" :dir="contentDir">
          <MenuTree :items="filteredTree" :lang="lang" :icons="icons" :downloaded="downloaded" />
        </div>
      </template>

      <!-- похожие материалы (соседи по меню родителя) -->
      <div v-else-if="sibs && sibs.list.length > 1" class="siblings">
        <button class="btn small" @click="showSiblings = !showSiblings">
          {{ t('same_subject') }} ({{ sibs.idx + 1 }} / {{ sibs.list.length }}) {{ showSiblings ? '▴' : '▾' }}
        </button>
        <div v-if="showSiblings" class="menu-tree" :dir="contentDir">
          <div class="items">
            <div v-for="(m, i) in sibs.list" :key="m.id" class="menu-unit" :class="{ selected: i === sibs.idx, gold: m.is_gold }">
              <router-link :to="pageRoute(lang, m.path)"><span>{{ m.title }}</span></router-link>
            </div>
          </div>
        </div>
      </div>

      <StatusNote v-if="bodyError" :error="bodyError" @retry="loadBody" />
      <div v-if="bodyLoading && !body" class="spinner"></div>

      <template v-if="body">
        <!-- лид идёт до оглавления; для старых скачанных страниц он ещё внутри body -->
        <HtmlContent v-if="body.lead" :html="body.lead" :lang="lang" class="page-lead" :dir="contentDir" @quote="onQuote" />

        <nav
          v-if="body.body_menu?.length"
          ref="tocEl"
          class="article-menu"
          :dir="contentDir"
          :class="{ 'is-collapsed': tocTall && !tocOpen }"
        >
          <div class="menu-name">{{ t('contents') }}</div>
          <div v-for="([tag, anchor, text], i) in body.body_menu" :key="i" :class="`nav-${tag}`">
            <a href="#" @click.prevent="content?.scrollToAnchor(anchor)">{{ text }}</a>
          </div>
        </nav>
        <button v-if="tocTall" type="button" class="link-btn toc-toggle" @click="toggleToc">
          {{ tocOpen ? t('collapse_toc') : t('expand_toc') }}
        </button>

        <article v-if="body.verses" class="verses" :dir="contentDir" :style="{ fontSize: 'var(--text-size)' }" @click="onVerseLine">
          <template v-for="(ch, ci) in body.verses" :key="ci">
            <h3 v-if="ch.title" v-html="ch.title"></h3>
            <p v-for="(l, li) in ch.lines" :key="li" class="verse"><span class="verse-text" v-html="l"></span></p>
          </template>
        </article>
        <HtmlContent v-else ref="content" :html="body.body" :lang="lang" class="article" :dir="contentDir" :style="{ fontSize: 'var(--text-size)' }" @quote="onQuote" />
      </template>

      <section v-if="isArticle" class="page-reactions-block">
        <h2>{{ t('reactions_title') }}</h2>
        <ReactionBar :page-id="page.id" />
      </section>

      <section v-if="body?.refs" class="references" :dir="contentDir">
        <h2>{{ t('references') }}</h2>
        <HtmlContent :html="body.refs" :lang="lang" tag="div" />
      </section>

      <div v-if="tags.length" class="page-tags" :dir="contentDir">
        <span class="page-tags-label">{{ t('tags') }}:</span>
        <router-link
          v-for="tag in tags"
          :key="tag.id"
          class="tag-chip"
          :to="{ name: 'tag', params: { lang, slug: tag.slug } }"
        >
          {{ tag.name }}
        </router-link>
      </div>

      <div v-if="sibs && sibs.list.length > 1" class="prev-next" :dir="contentDir">
        <router-link v-if="sibs.idx > 0" class="btn" :to="pageRoute(lang, sibs.list[sibs.idx - 1].path)">{{ rtl ? '→' : '←' }} {{ sibs.list[sibs.idx - 1].title }}</router-link>
        <span v-else></span>
        <router-link v-if="sibs.idx < sibs.list.length - 1" class="btn" :to="pageRoute(lang, sibs.list[sibs.idx + 1].path)">{{ sibs.list[sibs.idx + 1].title }} {{ rtl ? '←' : '→' }}</router-link>
      </div>
    </template>

    <ActionSheet
      v-if="ttsPicker"
      :preview="page?.title || ''"
      :actions="ttsActions"
      @action="onTtsSection"
      @close="ttsPicker = false"
    />
    <ActionSheet
      v-if="quoteSheet"
      :preview="sheetPreview"
      @close="quoteSheet = null"
    >
      <template #actions>
        <div class="sheet-action-row">
          <button type="button" class="sheet-action primary" @click="runQuote('note')">{{ t('add_to_note') }}</button>
          <button type="button" class="sheet-action" @click="runQuote('chat')">{{ t('to_chat') }}</button>
        </div>
        <button type="button" class="sheet-action" @click="runQuote('copy')">{{ t('copy') }}</button>
      </template>
    </ActionSheet>

    <ReaderSheet v-if="readerOpen" @close="readerOpen = false" />
    <ScrollBar />
  </div>
</template>
