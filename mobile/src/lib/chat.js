// Чат в приложении: гостевая сессия по токену устройства, комнаты,
// сообщения и короткоживущий тикет для WebSocket.
import { reactive } from 'vue'
import { apiRequest } from './net.js'
import { uiLang } from './i18n.js'
import { authHeaders as bearerHeaders } from './auth-token.js'
import { buildDoc } from './chat-format.js'

const TOKEN_KEY = 'chat_token'
const STRINGS_PREFIX = 'chat_strings_'
const DRAFT_PREFIX = 'chat_draft_'
const ROOM_KEY = 'chat_room'

const FALLBACK = {
  en: {
    title: 'Chat', rooms: 'Chat', send: 'Send', reply: 'Reply', cancel: 'Cancel',
    delete: 'Delete', edit: 'Edit', approve: 'Show to everyone', react: 'Reaction',
    translate: 'Translate', show_original: 'Hide translation', translating: 'Translating…',
    pending: 'Visible to moderators only', direct: 'Private reply, visible only to you and moderators',
    edited: 'edited', editing: 'Editing message', load_more: 'Show earlier messages', replying_to: 'Reply to',
    wait: 'You can send the next message in', closed: 'The chat is temporarily closed for new messages.',
    closed_staff: 'The chat is closed: only admins and moderators can write now.',
    guest_hint: 'Your messages are visible to moderators, and they will reply to you. To let everyone see your messages, register on the site and confirm your email.',
    greeting: 'Welcome! Ask a question about Scripture or the faith.',
    confirm_delete: 'Delete this message?',
    errors: {
      forbidden: 'Not allowed', banned: 'You are banned from the chat',
      muted: 'You are temporarily not allowed to write', invalid_body: 'The message is empty or invalid',
      too_long: 'The message is too long', rate_limited: 'You can send one message every 5 minutes',
      too_many_requests: 'Too many requests. Please wait a little.', closed: 'The chat is temporarily closed',
      cant_translate: 'Translation is not available', translate_failed: 'Could not translate the message',
      unauthorized: 'Chat session expired', not_found: 'Not found'
    },
    roles: { admin: 'admin', moderator: 'moderator', bot: 'bot' },
    login: 'Log in', login_title: 'Log in to the site', logout: 'Log out',
    account: 'Profile', email: 'Email address', password: 'Password',
    signup: 'Sign up',
    invalid_credentials: 'Invalid email or password',
    activation_required: 'Please confirm your email first.',
    account_blocked: 'Your account is blocked'
  },
  ru: {
    title: 'Чат', rooms: 'Чат', send: 'Отправить', reply: 'Ответить', cancel: 'Отмена',
    delete: 'Удалить', edit: 'Изменить', approve: 'Показать всем', react: 'Реакция',
    translate: 'Перевести', show_original: 'Скрыть перевод', translating: 'Перевожу…',
    pending: 'Видно только модераторам', direct: 'Личный ответ: видите только вы и модераторы',
    edited: 'изменено', editing: 'Редактирование сообщения', load_more: 'Показать более ранние', replying_to: 'Ответ для',
    wait: 'Следующее сообщение можно отправить через', closed: 'Чат временно закрыт для новых сообщений.',
    closed_staff: 'Чат закрыт: сейчас писать могут только админы и модераторы.',
    guest_hint: 'Ваши сообщения увидят модераторы и ответят вам. Чтобы ваши сообщения видели все участники, зарегистрируйтесь и подтвердите почту.',
    greeting: 'Добро пожаловать! Здесь можно задать вопрос о Священном Писании и о вере.',
    confirm_delete: 'Удалить сообщение?',
    errors: {
      forbidden: 'Недостаточно прав', banned: 'Вы заблокированы в чате',
      muted: 'Вам временно запрещено писать в чат', invalid_body: 'Сообщение пустое или имеет неверный формат',
      too_long: 'Сообщение слишком длинное', rate_limited: 'Писать можно не чаще одного сообщения в 5 минут',
      too_many_requests: 'Слишком много запросов. Подождите немного.', closed: 'Чат временно закрыт',
      cant_translate: 'Перевод недоступен', translate_failed: 'Не удалось перевести сообщение',
      unauthorized: 'Сессия чата истекла', not_found: 'Не найдено'
    },
    roles: { admin: 'админ', moderator: 'модератор', bot: 'бот' },
    login: 'Войти', login_title: 'Вход на сайт', logout: 'Выйти из профиля',
    account: 'Профиль пользователя', email: 'Email-адрес', password: 'Пароль',
    signup: 'Зарегистрироваться',
    invalid_credentials: 'Неверный email или пароль',
    activation_required: 'Необходимо сначала активировать аккаунт, перейдя по ссылке из письма на почте.',
    account_blocked: 'Ваш аккаунт заблокирован'
  }
}

function readToken() {
  try { return localStorage.getItem(TOKEN_KEY) || '' } catch { return '' }
}

function saveToken(token) {
  try { localStorage.setItem(TOKEN_KEY, token || '') } catch {}
}

export const chatState = reactive({
  token: readToken(),
  member: null,
  rooms: [],
  unread: { count: 0, replies: 0, rooms: [] },
  strings: FALLBACK[uiLang.value === 'ru' ? 'ru' : 'en'],
  stringsLang: null
})

export function hasChatToken() {
  return Boolean(chatState.token)
}

function authHeaders() {
  const bearer = bearerHeaders()
  if (bearer.Authorization) return bearer
  return chatState.token ? { 'X-Chat-Token': chatState.token } : {}
}

// После входа/выхода профиль в чате нужно получить заново: гость и
// пользователь — разные участники.
export function resetChatIdentity() {
  chatState.member = null
  chatState.rooms = []
  chatState.unread = { count: 0, replies: 0, rooms: [] }
}

// Язык интерфейса отправляем с каждым запросом: сервер по нему обновляет
// профиль участника и не должен угадывать его по Accept-Language.
function withLocale(params = {}) {
  return { locale: uiLang.value, ...params }
}

// Первый вход: сервер выдаёт токен устройства. Если токен уже есть,
// он возвращает того же участника (и обновляет язык интерфейса).
export async function ensureSession() {
  if (chatState.token && chatState.member) return chatState
  const data = await apiRequest('POST', '/api/chat/session', {
    data: { locale: uiLang.value },
    params: withLocale(),
    headers: authHeaders()
  })
  if (data.token) {
    chatState.token = data.token
    saveToken(chatState.token)
  }
  chatState.member = data.member || null
  chatState.rooms = data.rooms || []
  return chatState
}

export async function loadRooms() {
  const data = await apiRequest('GET', '/api/chat/rooms', { params: withLocale(), headers: authHeaders() })
  chatState.rooms = data.rooms || []
  return chatState.rooms
}

export async function loadMessages(slug, { before, after, limit } = {}) {
  const params = {}
  if (before) params.before = before
  if (after) params.after = after
  if (limit) params.limit = limit
  return apiRequest('GET', `/api/chat/rooms/${encodeURIComponent(slug)}/messages`, {
    params: withLocale(params), headers: authHeaders()
  })
}

export async function sendMessage(slug, text, replyToId = null) {
  const body = buildDoc(text)
  return apiRequest('POST', `/api/chat/rooms/${encodeURIComponent(slug)}/messages`, {
    data: { body, reply_to_id: replyToId || undefined, locale: uiLang.value },
    params: withLocale(),
    headers: authHeaders(),
    failover: false
  })
}

export async function editMessage(id, text) {
  const body = buildDoc(text)
  return apiRequest('PATCH', `/api/chat/messages/${id}`, {
    data: { body, locale: uiLang.value },
    params: withLocale(), headers: authHeaders(), failover: false
  })
}

export async function reactToMessage(id, emoji) {
  return apiRequest('POST', `/api/chat/messages/${id}/react`, {
    data: { emoji }, params: withLocale(), headers: authHeaders(), failover: false
  })
}

export async function translateMessage(id, to) {
  return apiRequest('POST', `/api/chat/messages/${id}/translate`, {
    data: { to }, params: withLocale(), headers: authHeaders()
  })
}

export async function deleteMessage(id) {
  return apiRequest('DELETE', `/api/chat/messages/${id}`, {
    params: withLocale(), headers: authHeaders(), failover: false
  })
}

export async function approveMessage(id) {
  return apiRequest('POST', `/api/chat/messages/${id}/approve`, {
    data: {}, params: withLocale(), headers: authHeaders(), failover: false
  })
}

export async function markChatRead(slug, id) {
  await apiRequest('POST', `/api/chat/rooms/${encodeURIComponent(slug)}/read`, {
    data: { id }, params: withLocale(), headers: authHeaders(), failover: false
  })
  await refreshUnread()
}

export async function refreshUnread() {
  if (!chatState.token) {
    chatState.unread = { count: 0, replies: 0, rooms: [] }
    return
  }
  try {
    const data = await apiRequest('GET', '/api/chat/unread', { params: withLocale(), headers: authHeaders() })
    chatState.unread = data || { count: 0, replies: 0, rooms: [] }
    const byId = new Map((chatState.unread.rooms || []).map((room) => [room.id, room]))
    chatState.rooms = chatState.rooms.map((room) => {
      const counts = byId.get(room.id)
      return counts
        ? { ...room, unread_count: counts.count, unread_replies: counts.replies }
        : room
    })
  } catch {
    // Счётчик не критичен: не мешаем экрану.
  }
}

export async function getCableTicket() {
  const data = await apiRequest('POST', '/api/chat/cable_ticket', { params: withLocale(), headers: authHeaders() })
  return data?.ticket || ''
}

// Подписи экрана: сервер отдаёт их на языке приложения (24 языка уже есть
// в config/locales/chat), в приложении остаётся только резервная копия.
export async function loadChatStrings(locale = uiLang.value) {
  const fallback = FALLBACK[locale === 'ru' ? 'ru' : 'en']
  let cached = null
  try { cached = JSON.parse(localStorage.getItem(STRINGS_PREFIX + locale) || 'null') } catch {}
  chatState.strings = { ...fallback, ...(cached || {}) }
  chatState.stringsLang = locale

  try {
    const data = await apiRequest('GET', '/api/chat/i18n', {
      params: { locale }, failover: true
    })
    if (data?.strings) {
      chatState.strings = { ...fallback, ...data.strings }
      try { localStorage.setItem(STRINGS_PREFIX + locale, JSON.stringify(data.strings)) } catch {}
    }
  } catch {
    // Остаёмся на кэше/резервном словаре.
  }
}

// Черновик сообщения на комнату: переживает переключение вкладок и перезапуск.
export function loadChatDraft(slug) {
  if (!slug) return ''
  try { return localStorage.getItem(DRAFT_PREFIX + slug) || '' } catch { return '' }
}

export function saveChatDraft(slug, text) {
  if (!slug) return
  try {
    if (text && text.trim()) localStorage.setItem(DRAFT_PREFIX + slug, text)
    else localStorage.removeItem(DRAFT_PREFIX + slug)
  } catch {}
}

export function rememberChatRoom(slug) {
  if (!slug) return
  try { localStorage.setItem(ROOM_KEY, slug) } catch {}
}

export function chatRoomForDraft() {
  let slug = ''
  try { slug = localStorage.getItem(ROOM_KEY) || '' } catch {}
  const rooms = chatState.rooms || []
  if (slug && (!rooms.length || rooms.some((room) => room.slug === slug))) return slug
  return rooms[0]?.slug || 'general'
}

// Цитата из статьи/стиха: добавляем в черновик последней комнаты, не теряя
// уже написанное, и возвращаем slug для перехода.
export function prepareChatDraft(text) {
  const slug = chatRoomForDraft()
  const value = String(text || '').trim()
  if (!value) return slug
  const existing = loadChatDraft(slug).trimEnd()
  saveChatDraft(slug, existing ? `${existing}\n\n${value}` : value)
  return slug
}

export function roomBySlug(slug) {
  return chatState.rooms.find((room) => room.slug === slug) || null
}

export function setRoom(payload) {
  if (!payload) return
  const index = chatState.rooms.findIndex((room) => room.id === payload.id)
  if (index >= 0) chatState.rooms[index] = { ...chatState.rooms[index], ...payload }
  else chatState.rooms.push(payload)
}
