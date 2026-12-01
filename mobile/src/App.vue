<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { App as CapApp } from '@capacitor/app'
import { initDb } from './lib/db.js'
import { initNetwork, onReconnect, online } from './lib/net.js'
import { loadManifest, fetchManifest } from './lib/manifest.js'
import { loadSyncState, syncAll } from './lib/sync.js'
import { update, checkUpdate, openUpdate, dismissUpdate } from './lib/update.js'
import { applyTheme, applyBrightness, settings } from './lib/settings.js'
import { bibForLocale } from './lib/config.js'
import { rememberCurrentScroll } from './router.js'
import { isOverlayOpen, isSelectionMode } from './lib/overlay.js'
import { t, isFirstRun, setUiLang } from './lib/i18n.js'
import { loadMe } from './lib/auth.js'
import AudioBar from './components/AudioBar.vue'
import TtsBar from './components/TtsBar.vue'
import BottomNav from './components/BottomNav.vue'
import LanguageDialog from './components/LanguageDialog.vue'
import Toast from './components/Toast.vue'

const ready = ref(false)
const fatal = ref(null)
const showLangDialog = ref(isFirstRun())
// При видимой полосе обновления/офлайна она сама занимает место под статус-баром
const hasStrip = computed(() => !online.value || (ready.value && update.version))
const router = useRouter()
const route = useRoute()

// Выбор при первом запуске сразу задаёт язык интерфейса, материалов и Библии.
function chooseLanguage(code) {
  setUiLang(code)
  settings.pagesLang = code
  settings.bible = bibForLocale(code)
  showLangDialog.value = false
  if (online.value) fetchManifest().catch(() => {})
}

onMounted(async () => {
  applyTheme()
  try {
    await initNetwork()
    await initDb()
    await loadManifest()
    await loadSyncState()
    ready.value = true
    applyBrightness()
  } catch (e) {
    console.error(e)
    fatal.value = e.message || String(e)
    return
  }

  syncAll()
  checkUpdate()
  loadMe()
  onReconnect(() => {
    syncAll({ force: true })
    checkUpdate()
    loadMe()
  })
  CapApp.addListener('resume', () => {
    syncAll()
    checkUpdate()
    loadMe()
  })
  CapApp.addListener('pause', rememberCurrentScroll)
  CapApp.addListener('backButton', ({ canGoBack }) => {
    // Открытый выбор языка/перевода закрывает сам себя, с экрана не уходим.
    if (isOverlayOpen() || isSelectionMode()) return
    if (canGoBack && route.name !== 'bible') router.back()
    else CapApp.exitApp()
  })
})
</script>

<template>
  <div class="app" :class="{ 'has-strip': hasStrip }">
    <LanguageDialog v-if="showLangDialog" @choose="chooseLanguage" />
    <template v-else>
      <div v-if="!online" class="offline-strip">{{ t('offline') }}</div>
      <div v-if="ready && update.version" class="update-strip">
        <span>{{ t('update_available') }} {{ update.version }}</span>
        <button class="update-go" @click="openUpdate">{{ t('download') }}</button>
        <button class="update-close" @click="dismissUpdate" :aria-label="t('later')">×</button>
      </div>
      <main class="main" :class="{ 'main-chat': route.name === 'chat' }">
        <div v-if="fatal" class="note error">{{ t('error') }}: {{ fatal }}</div>
        <div v-else-if="!ready" class="note">{{ t('loading') }}</div>
        <router-view v-else :key="$route.path" />
      </main>
      <AudioBar />
      <TtsBar />
      <BottomNav />
      <Toast />
    </template>
  </div>
</template>
