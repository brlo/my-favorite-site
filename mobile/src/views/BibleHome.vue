<script setup>
// Выбор перевода, книги и главы
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { t } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { books, bibleInfo, booksByCode } from '../lib/manifest.js'
import { chapterRoute } from '../router.js'
import { jpBoxBookName } from '../lib/jpbox.js'
import CalqueToggle from '../components/CalqueToggle.vue'
import FuriganaToggle from '../components/FuriganaToggle.vue'
import TranslationDialog from '../components/TranslationDialog.vue'

const route = useRoute()
const router = useRouter()
const tr = computed(() => route.params.tr || settings.bible)
const openBook = ref(route.query.book || null)
// названия книг jp-box в режиме 「正教」 — церковные, как на сайте
const isOrthodox = computed(() => tr.value === 'jp-box' && settings.jpBoxOrthodox)
// у этих переводов приложение строит <ruby>, поэтому фуригану есть что скрывать
const canToggleFurigana = computed(() => tr.value === 'jp-box' || tr.value === 'jp-ni')
const currentBible = computed(() => bibleInfo(tr.value))
const picking = ref(false)

onMounted(() => {
  if (openBook.value) {
    setTimeout(() => document.getElementById(`book-${openBook.value}`)?.scrollIntoView({ block: 'center' }), 50)
  }
})

const ot = computed(() => books.value.filter((b) => b.zavet === 1))
const nt = computed(() => books.value.filter((b) => b.zavet === 2))
const last = computed(() => settings.lastRead)

function chooseTr(code) {
  picking.value = false
  if (code === tr.value) return
  settings.bible = code
  router.replace({ name: 'bible', params: { tr: code }, query: route.query })
}

function toggleBook(code) {
  if (booksByCode.value[code]?.chapters === 1) {
    router.push(chapterRoute(tr.value, code, 1))
    return
  }
  openBook.value = openBook.value === code ? null : code
}
</script>

<template>
  <div class="page-pad">
    <header class="top-bar">
      <h1>{{ t('bible') }}</h1>
      <button type="button" class="tr-picker" @click="picking = true">
        <span class="tr-picker-text">
          <span class="tr-picker-name">{{ currentBible?.title || tr }}</span>
          <span v-if="currentBible?.desc" class="tr-picker-desc">{{ currentBible.desc }}</span>
        </span>
        <span class="tr-picker-arrow" aria-hidden="true">▾</span>
      </button>
    </header>

    <div v-if="canToggleFurigana" class="chapter-tools">
      <CalqueToggle v-if="tr === 'jp-box'" />
      <FuriganaToggle />
    </div>

    <router-link v-if="last" class="continue-btn" :to="chapterRoute(last.tr, last.book, last.chapter)">
      {{ t('continue_reading') }}: {{ jpBoxBookName(booksByCode[last.book], isOrthodox) }} {{ last.chapter }}
    </router-link>

    <section v-for="[title, list] in [[t('nt'), nt], [t('ot'), ot]]" :key="title" class="books">
      <h2>{{ title }}</h2>
      <div v-for="b in list" :key="b.code" :id="`book-${b.code}`" class="book">
        <button class="book-name" :class="{ open: openBook === b.code }" @click="toggleBook(b.code)">
          {{ jpBoxBookName(b, isOrthodox) }}
        </button>
        <div v-if="openBook === b.code" class="chapters-grid">
          <router-link v-for="n in b.chapters" :key="n" :to="chapterRoute(tr, b.code, n)">{{ n }}</router-link>
        </div>
      </div>
    </section>

    <TranslationDialog
      v-if="picking"
      :model-value="tr"
      @choose="chooseTr"
      @close="picking = false"
    />
  </div>
</template>
