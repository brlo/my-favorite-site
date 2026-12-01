<script setup>
import { ref, computed, onMounted } from 'vue'
import { t, uiLang, setUiLang, LOCALE_NAMES } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { online, checkConnection } from '../lib/net.js'
import { bibleList, fetchManifest } from '../lib/manifest.js'
import { installedBibles, installBible, deleteBible, installing } from '../lib/bible.js'
import { bodiesStats, clearBodies, usedLangs } from '../lib/materials.js'
import { filesStats, clearFiles } from '../lib/files.js'
import { syncAll, syncing, lastSync, syncError } from '../lib/sync.js'
import { formatBytes } from '../lib/text.js'
import { openExternal } from '../router.js'
import { useRouter } from 'vue-router'
import { route, viaGateway } from '../lib/route.js'
import { update, checkUpdate, openUpdate } from '../lib/update.js'
import { authState, loadMe, logout } from '../lib/auth.js'
import { chatState, loadChatStrings } from '../lib/chat.js'
import LanguageDialog from '../components/LanguageDialog.vue'

const router = useRouter()
const strings = computed(() => chatState.strings)
const checking = ref(false)
const checkingUpdate = ref(false)
const pickingLang = ref(false)

async function checkNow() {
  checking.value = true
  try {
    await checkConnection()
  } finally {
    checking.value = false
  }
}

async function checkUpdates() {
  checkingUpdate.value = true
  try {
    const found = await checkUpdate({ force: true })
    if (found) await openUpdate()
  } finally {
    checkingUpdate.value = false
  }
}

const installed = ref({})
const bodies = ref([])
const files = ref({})
const langs = ref([])
const version = __APP_VERSION__

async function refresh() {
  installed.value = await installedBibles()
  bodies.value = await bodiesStats()
  files.value = await filesStats()
  langs.value = await usedLangs()
}
onMounted(refresh)
onMounted(() => {
  loadChatStrings(uiLang.value)
  loadMe()
})

async function openLogin() {
  router.push({ path: '/login', query: { redirect: '/settings' } })
}

function openSignup() {
  const base = route.base || 'http://localhost'
  openExternal(`${base}/${uiLang.value}/signup`)
}

async function doLogout() {
  await logout()
}

const lastSyncText = computed(() => (lastSync.value ? new Date(lastSync.value).toLocaleString() : t('never')))

async function changeUiLang(code) {
  pickingLang.value = false
  if (code === uiLang.value) return
  setUiLang(code)
  if (online.value) await fetchManifest().catch(() => {})
}

async function install(tr) {
  try { await installBible(tr) } catch (e) { alert(e.message) }
  await refresh()
}

async function removeBible(tr) {
  if (!confirm(t('confirm_delete'))) return
  await deleteBible(tr)
  await refresh()
}

async function removeBodies(lang) {
  if (!confirm(t('confirm_delete'))) return
  await clearBodies(lang)
  await refresh()
}

async function removeFiles(kind) {
  if (!confirm(t('confirm_delete'))) return
  await clearFiles(kind)
  await refresh()
}

async function syncNow() {
  await syncAll({ force: true })
  await refresh()
}
</script>

<template>
  <div class="page-pad settings">
    <header class="top-bar"><h1>{{ t('settings') }}</h1></header>

    <section class="account-section">
      <h2>{{ strings.account }}</h2>
      <template v-if="authState.user">
        <p class="account-user">
          {{ authState.user.name }}
          <span v-if="authState.user.chat_admin" class="chat-role">{{ strings.roles?.admin }}</span>
        </p>
        <button type="button" class="btn" :disabled="authState.loading" @click="doLogout">{{ strings.logout }}</button>
      </template>
      <template v-else>
        <div class="btn-group">
          <button type="button" class="btn" :disabled="authState.loading" @click="openLogin">{{ strings.login }}</button>
          <button type="button" class="btn small" @click="openSignup">{{ strings.signup }}</button>
        </div>
      </template>
    </section>

    <section>
      <div class="setting-field">
        <span class="setting-label">{{ t('ui_lang') }}</span>
        <button type="button" class="setting-value" @click="pickingLang = true">
          <span class="setting-value-name">{{ LOCALE_NAMES[uiLang] }}</span>
          <span class="setting-chevron" aria-hidden="true">›</span>
        </button>
      </div>
      <label>{{ t('font_size') }}: {{ settings.fontSize }}
        <input v-model.number="settings.fontSize" type="range" min="14" max="30" step="1" />
      </label>
      <p class="font-preview" :style="{ fontSize: `${settings.fontSize}px` }" dir="auto">
        {{ t('font_sample') }}
      </p>
      <label>{{ t('theme') }}
        <select v-model="settings.theme">
          <option value="auto">{{ t('theme_auto') }}</option>
          <option value="light">{{ t('theme_light') }}</option>
          <option value="sepia">{{ t('theme_sepia') }}</option>
          <option value="dark">{{ t('theme_dark') }}</option>
          <option value="black">{{ t('theme_black') }}</option>
        </select>
      </label>
    </section>

    <section>
      <h2>{{ t('status') }}</h2>
      <p>{{ online ? t('online') : t('offline') }}</p>
      <p class="muted">{{ t('last_sync') }}: {{ lastSyncText }}</p>
      <p v-if="syncError" class="muted">{{ t('error') }}: {{ syncError }}</p>
      <p>{{ t('version') }}: {{ version }}</p>
      <p>{{ t('connection') }}: {{ viaGateway ? t('via_gateway') : t('direct') }}</p>
      <div class="settings-actions">
        <button class="btn small" :disabled="!online || checking" @click="checkNow">{{ checking ? t('checking') : t('check_connection') }}</button>
        <button class="btn small" :disabled="!online || checkingUpdate" @click="checkUpdates">{{ checkingUpdate ? t('checking') : t('check_updates') }}</button>
        <button class="btn small btn-primary btn-wide" :disabled="!online || syncing" @click="syncNow">{{ syncing ? t('syncing') : t('sync_now') }}</button>
      </div>
    </section>

    <section>
      <h2>{{ t('downloaded_bibles') }}</h2>
      <div v-for="b in bibleList" :key="b.tr_code" class="row">
        <div>
          <div>{{ b.title }}</div>
          <div class="muted small">{{ b.desc }}</div>
        </div>
        <span v-if="installing[b.tr_code]" class="muted">{{ installing[b.tr_code].stage === 'indexing' ? `${t('indexing')} ${installing[b.tr_code].progress}%` : t('downloading') }}</span>
        <button v-else-if="installed[b.tr_code]" class="btn small" @click="removeBible(b.tr_code)">{{ t('delete') }}</button>
        <button v-else class="btn small" :disabled="!online" @click="install(b.tr_code)">⬇</button>
      </div>
    </section>

    <section>
      <h2>{{ t('downloaded_pages') }}</h2>
      <div v-for="l in langs" :key="l" class="row">
        <span>{{ l }}</span>
        <template v-for="b in bodies.filter((x) => x.lang === l)" :key="b.lang">
          <span class="muted">{{ b.cnt }} {{ t('pages_count') }}, {{ formatBytes(b.size) }}</span>
          <button class="btn small" @click="removeBodies(l)">{{ t('clear') }}</button>
        </template>
      </div>
    </section>

    <section>
      <h2>{{ t('storage') }}</h2>
      <div class="row">
        <span>{{ t('audio_files') }}: {{ files.audio?.cnt || 0 }}, {{ formatBytes(files.audio?.size) }}</span>
        <button class="btn small" :disabled="!files.audio" @click="removeFiles('audio')">{{ t('clear') }}</button>
      </div>
      <div class="row">
        <span>{{ t('images') }}: {{ files.images?.cnt || 0 }}, {{ formatBytes(files.images?.size) }}</span>
        <button class="btn small" :disabled="!files.images" @click="removeFiles('images')">{{ t('clear') }}</button>
      </div>
    </section>

    <section>
      <button class="link-btn" @click="openExternal(route.base)">{{ t('open_site') }}</button>
      <p class="muted small">Bibleox {{ version }}</p>
    </section>

    <LanguageDialog
      v-if="pickingLang"
      mode="settings"
      @choose="changeUiLang"
      @close="pickingLang = false"
    />
  </div>
</template>
