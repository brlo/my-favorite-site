<script setup>
// Вход по аккаунту сайта. После входа токен хранится на устройстве,
// а чат начинает работать от имени пользователя (админ пишет сразу для всех).
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { t, uiLang } from '../lib/i18n.js'
import { chatState, loadChatStrings } from '../lib/chat.js'
import { authState, login, logout } from '../lib/auth.js'
import { route as netRoute } from '../lib/route.js'
import { openExternal } from '../router.js'

const route = useRoute()
const router = useRouter()
const strings = computed(() => chatState.strings)
const email = ref('')
const password = ref('')
const error = ref(null)

onMounted(async () => {
  if (chatState.stringsLang !== uiLang.value) await loadChatStrings(uiLang.value)
})

async function submit() {
  error.value = null
  if (!email.value.trim() || !password.value) {
    error.value = t('error')
    return
  }
  try {
    await login(email.value.trim(), password.value)
    const target = String(route.query.redirect || '')
    router.replace(target.startsWith('/') && !target.startsWith('//') ? target : '/chat')
  } catch (e) {
    error.value = authError(e)
  }
}

function authError(e) {
  const code = e?.code || e?.data?.code
  const localized = code ? (strings.value[code] || strings.value.errors?.[code]) : null
  if (localized) return localized
  if (e?.offline || e?.message === 'offline') return t('offline')
  if (e?.status === 401) return strings.value.invalid_credentials || t('error')
  if (e?.status === 429) return strings.value.errors?.too_many_requests || t('error')
  return `${t('error')}${e?.status ? ` ${e.status}` : ''}`
}

async function doLogout() {
  await logout()
}

function openSignup() {
  const base = netRoute.base || 'http://localhost'
  openExternal(`${base}/${uiLang.value}/signup`)
}
</script>

<template>
  <div class="page-pad login-page">
    <header class="top-bar"><h1>{{ strings.login_title }}</h1></header>

    <p v-if="authState.user" class="login-note">
      {{ authState.user.name }}
      <span v-if="authState.user.chat_admin" class="chat-role">{{ strings.roles?.admin }}</span>
    </p>

    <form class="login-form" @submit.prevent="submit">
      <label>
        <span class="setting-label">{{ strings.email }}</span>
        <input
          v-model="email"
          type="email"
          inputmode="email"
          autocomplete="email"
          autocapitalize="off"
          spellcheck="false"
          :disabled="authState.loading"
        />
      </label>
      <label>
        <span class="setting-label">{{ strings.password }}</span>
        <input
          v-model="password"
          type="password"
          autocomplete="current-password"
          :disabled="authState.loading"
        />
      </label>
      <p v-if="error" class="note error">{{ error }}</p>
      <button type="submit" class="btn login-submit" :disabled="authState.loading">
        {{ authState.loading ? t('loading') : strings.login }}
      </button>
    </form>

    <div class="login-links">
      <button type="button" class="link-btn" @click="openSignup">{{ strings.signup }}</button>
      <button v-if="authState.user" type="button" class="link-btn" @click="doLogout">{{ strings.logout }}</button>
    </div>
  </div>
</template>
