// Токен входа в приложение. Хранится отдельно от гостевого токена чата:
// пока пользователь вошёл, запросы идут с Authorization: Bearer.
import { ref } from 'vue'

const KEY = 'auth_token'

function readToken() {
  try { return localStorage.getItem(KEY) || '' } catch { return '' }
}

export const authToken = ref(readToken())

export function setAuthToken(token) {
  authToken.value = token || ''
  try {
    if (authToken.value) localStorage.setItem(KEY, authToken.value)
    else localStorage.removeItem(KEY)
  } catch {}
}

export function authHeaders() {
  return authToken.value ? { Authorization: `Bearer ${authToken.value}` } : {}
}
