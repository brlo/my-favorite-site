// Вход по аккаунту сайта. Токен — долгоживущий, в базе только digest;
// при выходе текущий токен отзывается.
import { reactive } from 'vue'
import { apiRequest } from './net.js'
import { authToken, setAuthToken, authHeaders } from './auth-token.js'
import { chatState, resetChatIdentity } from './chat.js'

const USER_KEY = 'auth_user'

function readUser() {
  try { return JSON.parse(localStorage.getItem(USER_KEY) || 'null') } catch { return null }
}

function saveUser(user) {
  try {
    if (user) localStorage.setItem(USER_KEY, JSON.stringify(user))
    else localStorage.removeItem(USER_KEY)
  } catch {}
}

export const authState = reactive({
  user: authToken.value ? readUser() : null,
  loading: false,
  ready: false
})

export function isLoggedIn() {
  return Boolean(authToken.value)
}

export async function login(email, password) {
  authState.loading = true
  try {
    const headers = { ...authHeaders() }
    // Гостевой профиль чата сервер может присоединить к аккаунту.
    if (chatState.token) headers['X-Chat-Token'] = chatState.token
    const data = await apiRequest('POST', '/api/auth/login', {
      data: { email, password }, headers, failover: false
    })
    setAuthToken(data.token)
    authState.user = data.user || null
    saveUser(authState.user)
    resetChatIdentity()
    return authState.user
  } finally {
    authState.loading = false
  }
}

export async function logout() {
  authState.loading = true
  try {
    await apiRequest('DELETE', '/api/auth/session', { headers: authHeaders(), failover: false })
  } catch {
    // Токен всё равно убираем с устройства.
  }
  setAuthToken('')
  authState.user = null
  saveUser(null)
  resetChatIdentity()
  authState.ready = true
  authState.loading = false
}

// Проверка сохранённого токена при запуске. Сетевые ошибки не выкидывают
// пользователя из аккаунта; 401 — выкидывают.
export async function loadMe() {
  if (!authToken.value) {
    authState.user = null
    authState.ready = true
    return null
  }
  try {
    const data = await apiRequest('GET', '/api/auth/me', { headers: authHeaders() })
    authState.user = data.user || null
    saveUser(authState.user)
  } catch (e) {
    if (e?.status === 401) {
      setAuthToken('')
      authState.user = null
      saveUser(null)
      resetChatIdentity()
    }
  } finally {
    authState.ready = true
  }
  return authState.user
}
