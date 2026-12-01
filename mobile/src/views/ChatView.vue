<script setup>
// Экран чата: список комнат, лента, отправка, ответы, реакции и перевод.
// Живые сообщения приходят по WebSocket; если сокет не поднялся, экран
// сам переходит на редкий polling.
import { ref, reactive, computed, onMounted, onUnmounted, nextTick, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { t, uiLang } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { online } from '../lib/net.js'
import { route as netRoute } from '../lib/route.js'
import {
  chatState, ensureSession, loadMessages, sendMessage, editMessage, reactToMessage, translateMessage,
  deleteMessage, approveMessage, markChatRead, loadChatStrings, setRoom, roomBySlug,
  loadChatDraft, saveChatDraft, rememberChatRoom
} from '../lib/chat.js'
import { ChatSocket } from '../lib/chat-socket.js'
import { CHAT_EMOJIS } from '../lib/chat-format.js'
import { openHref, openExternal } from '../router.js'
import { showToast } from '../lib/toast.js'
import { authState } from '../lib/auth.js'
import ActionSheet from '../components/ActionSheet.vue'

const route = useRoute()
const router = useRouter()

const slug = computed(() => String(route.params.room || ''))
const strings = computed(() => chatState.strings)
const rooms = computed(() => chatState.rooms)
const room = computed(() => (slug.value ? roomBySlug(slug.value) : null))
const member = computed(() => chatState.member)
const showRoomList = computed(() => rooms.value.length > 1)

const messages = ref([])
const loading = ref(true)
const error = ref(null)
const status = ref('idle')
const text = ref('')
const replyTo = ref(null)
const sending = ref(false)
const waitLeft = ref(0)
const hasMore = ref(false)
const translations = reactive({})
const showOriginal = reactive({})
const listEl = ref(null)
const composerEl = ref(null)
const atBottom = ref(true)
const sheet = ref(null)
const editing = ref(null)
const justSent = new Set()

let alive = true
let roomSlug = ''
let socket = null
let pollTimer = null
let waitTimer = null
let readTimer = null
let refreshing = false

const canSend = computed(() => (
  online.value && !sending.value &&
  (Boolean(editing.value) || waitLeft.value <= 0) &&
  Boolean(text.value.trim()) && room.value?.can_post !== false
))

const ICONS = {
  reply: 'M9 17 4 12l5-5M4 12h9a6 6 0 0 1 6 6v1',
  translate: 'M4 5h10M9 3v2c0 4-2 7-5 9M6 12c1 2 3 4 6 5M13 19l4-8 4 8M14.5 16h5',
  edit: 'M4 20h4L19 9a2.8 2.8 0 0 0-4-4L4 16v4ZM13.5 6.5l4 4',
  approve: 'M5 12l4 4L19 6',
  delete: 'M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14M10 11v6M14 11v6'
}

const canReply = computed(() => room.value?.can_post !== false && member.value)

const messageActions = computed(() => {
  const m = sheet.value
  if (!m) return []
  const s = strings.value
  const list = []
  if (canReply.value) list.push({ key: 'reply', label: s.reply, icon: ICONS.reply })
  if (m.can?.translate) {
    const translated = Boolean(translations[m.id])
    const showingOriginal = Boolean(showOriginal[m.id])
    list.push({
      key: 'translate',
      label: translated && !showingOriginal ? s.show_original : s.translate,
      icon: ICONS.translate
    })
  }
  if (m.can?.edit) list.push({ key: 'edit', label: s.edit, icon: ICONS.edit })
  if (m.can?.approve) list.push({ key: 'approve', label: s.approve, icon: ICONS.approve })
  if (m.can?.delete) list.push({ key: 'delete', label: s.delete, icon: ICONS.delete })
  return list
})

const sheetPreview = computed(() => preview(sheet.value))

onMounted(async () => {
  document.addEventListener('visibilitychange', onVisibility)
  await boot()
})

onUnmounted(() => {
  if (!editing.value) saveChatDraft(roomSlug, text.value)
  alive = false
  document.removeEventListener('visibilitychange', onVisibility)
  closeSocket()
  stopPolling()
  clearTimeout(readTimer)
  clearInterval(waitTimer)
})

watch(online, (value) => {
  if (!slug.value) return
  if (value) {
    connectSocket()
    refresh({ silent: true })
  } else {
    status.value = 'offline'
    closeSocket()
    stopPolling()
  }
})

// Черновик комнаты сохраняется на каждое изменение и при уходе с экрана.
// Заодно подгоняем высоту поля после того, как v-model обновил DOM.
watch(text, (value) => {
  if (slug.value && !editing.value) saveChatDraft(slug.value, value)
  nextTick(() => autoGrowComposer())
})

// Пока идёт загрузка, поля в DOM ещё нет: подгоняем высоту, когда экран
// уже отрисован (важно для черновика, восстановленного из цитаты).
watch(loading, (value) => {
  if (value) return
  nextTick(() => {
    autoGrowComposer()
    if (atBottom.value) scrollToBottom()
  })
})

// Маршрут до сервера мог переключиться на шлюз — сокет нужно поднять заново.
watch(() => netRoute.base, () => {
  if (!slug.value) return
  closeSocket()
  connectSocket()
  refresh({ silent: true })
})

async function boot() {
  loading.value = true
  error.value = null
  try {
    await ensureSession()
    await loadChatStrings(uiLang.value)
    if (!alive) return

    if (!slug.value) {
      loading.value = false
      if (rooms.value.length === 1) await router.replace(`/chat/${rooms.value[0].slug}`)
      return
    }

    await enterRoom()
  } catch (e) {
    error.value = errorText(e)
    loading.value = false
  }
}

async function enterRoom() {
  loading.value = true
  error.value = null
  messages.value = []
  hasMore.value = false
  replyTo.value = null
  roomSlug = slug.value
  text.value = loadChatDraft(slug.value)
  rememberChatRoom(slug.value)
  for (const key of Object.keys(translations)) delete translations[key]
  for (const key of Object.keys(showOriginal)) delete showOriginal[key]
  justSent.clear()

  try {
    const data = await loadMessages(slug.value)
    if (!alive) return
    setRoom(data.room)
    messages.value = data.messages || []
    hasMore.value = Boolean(data.has_more)
    waitLeft.value = Number(data.wait_seconds) || 0
    applyWaitTimer()
    await nextTick()
    scrollToBottom()
    if (composerEl.value) autoGrow({ target: composerEl.value })
    scheduleRead()
    connectSocket()
    startPollingIfNeeded()
  } catch (e) {
    error.value = errorText(e)
  } finally {
    loading.value = false
  }
}

async function refresh({ silent = false } = {}) {
  if (!slug.value || refreshing) return
  refreshing = true
  try {
    const data = await loadMessages(slug.value)
    if (!alive) return
    const wasAtBottom = atBottom.value
    setRoom(data.room)
    messages.value = data.messages || []
    hasMore.value = Boolean(data.has_more)
    const serverWait = Number(data.wait_seconds) || 0
    if (serverWait !== waitLeft.value) {
      waitLeft.value = serverWait
      applyWaitTimer()
    }
    if (wasAtBottom) {
      await nextTick()
      scrollToBottom()
    }
    scheduleRead()
  } catch (e) {
    if (!silent) error.value = errorText(e)
  } finally {
    refreshing = false
  }
}

// Новое сообщение: дотягиваем только хвост, чтобы не потерять уже
// подгруженную историю и позицию прокрутки.
async function refreshNew() {
  if (!slug.value || refreshing) return
  refreshing = true
  try {
    const after = messages.value.at(-1)?.id
    const data = after ? await loadMessages(slug.value, { after }) : await loadMessages(slug.value)
    if (!alive) return
    const incoming = data.messages || []
    if (incoming.length) {
      const known = new Set(messages.value.map((m) => m.id))
      messages.value = [...messages.value, ...incoming.filter((m) => !known.has(m.id))]
      setRoom(data.room)
      if (atBottom.value) {
        await nextTick()
        scrollToBottom()
      }
    }
    scheduleRead()
  } catch {
    // Догоним следующим событием или polling.
  } finally {
    refreshing = false
  }
}

async function loadMore() {
  if (!hasMore.value || !messages.value.length) return
  const el = listEl.value
  const previousHeight = el?.scrollHeight || 0
  try {
    const data = await loadMessages(slug.value, { before: messages.value[0].id })
    if (!alive) return
    messages.value = [...(data.messages || []), ...messages.value]
    hasMore.value = Boolean(data.has_more)
    await nextTick()
    if (el) el.scrollTop += el.scrollHeight - previousHeight
  } catch (e) {
    showToast(errorText(e))
  }
}

function connectSocket() {
  if (!alive || !room.value) return
  if (socket) {
    socket.connect()
    return
  }
  socket = new ChatSocket({
    roomId: room.value.id,
    onEvent: onSocketEvent,
    onStatus: (next) => {
      status.value = next
      if (next === 'connected') stopPolling()
      else startPollingIfNeeded()
    }
  })
  socket.connect()
}

function closeSocket() {
  if (socket) {
    socket.disconnect()
    socket = null
  }
}

function startPollingIfNeeded() {
  if (!alive || pollTimer || !online.value || status.value === 'connected') return
  pollTimer = setInterval(() => {
    if (document.visibilityState !== 'visible' || !online.value) return
    if (messages.value.length) refreshNew()
    else refresh({ silent: true })
  }, 10000)
}

function stopPolling() {
  if (pollTimer) {
    clearInterval(pollTimer)
    pollTimer = null
  }
}

function onVisibility() {
  if (!slug.value) return
  if (document.hidden) {
    closeSocket()
    stopPolling()
    return
  }
  connectSocket()
  refresh({ silent: true })
}

function onSocketEvent(event) {
  if (!event) return
  if (event.type === 'remove') {
    // Не удаляем локально: для своего скрытого сообщения публичный поток
    // присылает remove, а личный — upsert. Перечитывание ленты расставит всё
    // по правам зрителя.
    refresh({ silent: true })
    return
  }
  if (event.type === 'reactions') {
    const m = messages.value.find((row) => row.id === event.id)
    if (m) m.reactions = event.reactions || {}
    return
  }
  if (event.type === 'room') {
    if (room.value) {
      room.value.posting_closed = Boolean(event.posting_closed)
      room.value.can_post = !event.posting_closed || Boolean(member.value?.staff)
    }
    return
  }
  if (event.type === 'upsert') {
    if (justSent.has(event.id)) {
      justSent.delete(event.id)
      return
    }
    const lastId = messages.value.at(-1)?.id || 0
    if (event.id && event.id > lastId) refreshNew()
    else refresh({ silent: true })
  }
}

async function send() {
  if (!canSend.value) return
  if (editing.value) return saveEdit()
  sending.value = true
  try {
    const data = await sendMessage(slug.value, text.value, replyTo.value?.id)
    if (!alive) return
    const message = data.message
    if (message) {
      justSent.add(message.id)
      setTimeout(() => justSent.delete(message.id), 15000)
      if (!messages.value.some((row) => row.id === message.id)) messages.value.push(message)
    }
    text.value = ''
    replyTo.value = null
    waitLeft.value = Number(data.retry_after) || 0
    applyWaitTimer()
    await nextTick()
    scrollToBottom()
    if (composerEl.value) autoGrow({ target: composerEl.value })
    scheduleRead()
  } catch (e) {
    if (e.code === 'rate_limited' && e.data?.retry_after) {
      waitLeft.value = Number(e.data.retry_after) || 0
      applyWaitTimer()
    }
    showToast(errorText(e))
  } finally {
    sending.value = false
  }
}

async function saveEdit() {
  const m = editing.value
  if (!m || !text.value.trim()) return
  sending.value = true
  try {
    const data = await editMessage(m.id, text.value)
    if (!alive) return
    if (data?.message) Object.assign(m, data.message)
    editing.value = null
    text.value = loadChatDraft(slug.value)
    await nextTick()
    scrollToBottom()
    if (composerEl.value) autoGrow({ target: composerEl.value })
  } catch (e) {
    if (e.code === 'rate_limited' && e.data?.retry_after) {
      waitLeft.value = Number(e.data.retry_after) || 0
      applyWaitTimer()
    }
    showToast(errorText(e))
  } finally {
    sending.value = false
  }
}

function applyWaitTimer() {
  clearInterval(waitTimer)
  if (waitLeft.value <= 0) return
  waitTimer = setInterval(() => {
    waitLeft.value = Math.max(0, waitLeft.value - 1)
    if (waitLeft.value === 0) clearInterval(waitTimer)
  }, 1000)
}

function scheduleRead() {
  clearTimeout(readTimer)
  readTimer = setTimeout(() => {
    const last = messages.value.at(-1)
    if (last && slug.value && document.visibilityState === 'visible') {
      markChatRead(slug.value, last.id).catch(() => {})
    }
  }, 1200)
}

function onScroll() {
  const el = listEl.value
  if (!el) return
  atBottom.value = el.scrollHeight - el.scrollTop - el.clientHeight < 80
}

function scrollToBottom() {
  const el = listEl.value
  if (el) el.scrollTop = el.scrollHeight
}

function openMessageSheet(m) {
  sheet.value = m
}

function onMessageAction(key) {
  const m = sheet.value
  sheet.value = null
  if (!m) return

  if (key === 'reply') {
    if (editing.value) text.value = loadChatDraft(slug.value)
    editing.value = null
    replyTo.value = m
    nextTick(() => composerEl.value?.focus())
    return
  }
  if (key === 'edit') {
    startEdit(m)
    return
  }
  if (key === 'translate') {
    toggleTranslation(m)
    return
  }
  if (key === 'approve') {
    approve(m)
    return
  }
  if (key === 'delete') {
    remove(m)
  }
}

async function toggleReaction(m, emoji) {
  if (!m?.can?.react) return
  try {
    const data = await reactToMessage(m.id, emoji)
    m.reactions = data.reactions || {}
    m.my_reactions = data.active
      ? [...(m.my_reactions || []), emoji]
      : (m.my_reactions || []).filter((e) => e !== emoji)
  } catch (e) {
    showToast(errorText(e))
  }
}

async function onSheetReaction(emoji) {
  const m = sheet.value
  if (!m) return
  sheet.value = null
  await toggleReaction(m, emoji)
}

function onReactionFor(m, emoji) {
  toggleReaction(m, emoji)
}

function startEdit(m) {
  if (!m?.can?.edit) return
  replyTo.value = null
  editing.value = m
  text.value = m.body_text || ''
  nextTick(() => {
    composerEl.value?.focus()
    if (composerEl.value) autoGrow({ target: composerEl.value })
  })
}

function cancelEdit() {
  editing.value = null
  text.value = loadChatDraft(slug.value)
}

async function toggleTranslation(m) {
  if (translations[m.id]) {
    showOriginal[m.id] = !showOriginal[m.id]
    return
  }
  try {
    const data = await translateMessage(m.id, uiLang.value)
    translations[m.id] = data.html
    showOriginal[m.id] = false
  } catch (e) {
    showToast(errorText(e))
  }
}

async function approve(m) {
  try {
    const data = await approveMessage(m.id)
    if (data?.message) Object.assign(m, data.message)
  } catch (e) {
    showToast(errorText(e))
  }
}

async function remove(m) {
  if (!window.confirm(strings.value.confirm_delete)) return
  try {
    await deleteMessage(m.id)
    messages.value = messages.value.filter((row) => row.id !== m.id)
  } catch (e) {
    showToast(errorText(e))
  }
}

function onMessageClick(m, event) {
  if (window.getSelection?.()?.toString()) return
  if (event.target?.closest?.('a, button, .chat-reaction, .chat-act')) return
  openMessageSheet(m)
}

function onBodyClick(event) {
  const link = event.target?.closest?.('a')
  if (!link) return
  event.preventDefault()
  const href = link.getAttribute('href')
  if (!href) return
  if (!openHref(href, { lang: settings.pagesLang })) openExternal(href)
}

function autoGrow(event) {
  autoGrowComposer(event?.target)
}

// Поле растёт до разумного предела (не выше 35% экрана и 200px), дальше
// появляется внутренняя прокрутка.
function autoGrowComposer(el = composerEl.value) {
  if (!el) return
  el.style.height = 'auto'
  const max = Math.min(200, Math.round(window.innerHeight * 0.35))
  const height = Math.max(40, Math.min(el.scrollHeight, max))
  el.style.height = `${height}px`
  el.style.overflowY = el.scrollHeight > max ? 'auto' : 'hidden'
}

function goLogin() {
  const target = slug.value ? `/chat/${slug.value}` : '/chat'
  router.push({ path: '/login', query: { redirect: target } })
}

function preview(m) {
  return (m?.body_text || '').slice(0, 200)
}

function roleLabel(author) {
  if (!author?.staff && !author?.bot) return ''
  return strings.value.roles?.[author.role] || author.role
}

function formatTime(iso) {
  const date = new Date(iso)
  const sameDay = date.toDateString() === new Date().toDateString()
  try {
    return new Intl.DateTimeFormat(uiLang.value, sameDay
      ? { hour: '2-digit', minute: '2-digit' }
      : { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }).format(date)
  } catch {
    return ''
  }
}

function waitText(seconds) {
  const value = Math.max(0, Number(seconds) || 0)
  const m = Math.floor(value / 60)
  const s = value % 60
  return `${m}:${String(s).padStart(2, '0')}`
}

function errorText(e) {
  if (e?.offline || e?.message === 'offline') return t('offline')
  const code = e?.code || e?.data?.code
  const localized = code ? strings.value.errors?.[code] : null
  if (localized) return localized
  if (e?.status) return `${t('error')} ${e.status}`
  return e?.message ? e.message : t('error')
}

const AVATAR_COLORS = ['#b56576', '#6d597a', '#355070', '#2a9d8f', '#e76f51', '#8a5a44', '#4f772d', '#3d5a80']
function avatarColor(m) {
  return AVATAR_COLORS[(m.author?.id || 0) % AVATAR_COLORS.length]
}
function initial(m) {
  return (m.author?.nickname || '?').slice(0, 1).toUpperCase()
}
</script>

<template>
  <div class="chat-page">
    <header class="chat-head">
      <button v-if="showRoomList && slug" type="button" class="icon-btn chat-back" @click="router.replace('/chat')">‹</button>
      <h1>{{ slug ? (room?.title || strings.title) : strings.rooms }}</h1>
      <button v-if="!authState.user" type="button" class="chat-login" @click="goLogin">{{ strings.login }}</button>
      <span v-else class="chat-user" :title="authState.user.name">
        {{ authState.user.name }}
        <span v-if="authState.user.chat_admin" class="chat-role">{{ strings.roles?.admin }}</span>
      </span>
      <span v-if="slug" class="chat-net" :class="status" :title="status"></span>
    </header>

    <div v-if="loading" class="note">{{ t('loading') }}</div>
    <div v-else-if="error" class="chat-error">
      <p class="note error">{{ error }}</p>
      <button type="button" class="btn small" @click="boot">{{ t('retry') }}</button>
    </div>

    <template v-else-if="!slug">
      <div class="chat-rooms">
        <router-link
          v-for="item in rooms"
          :key="item.slug"
          :to="`/chat/${item.slug}`"
          class="chat-room"
        >
          <span class="chat-room-name">{{ item.title }}</span>
          <span v-if="item.unread_count" class="chat-room-badge">{{ item.unread_count > 99 ? '99+' : item.unread_count }}</span>
          <span class="chat-room-arrow" aria-hidden="true">›</span>
        </router-link>
      </div>
      <p v-if="!rooms.length" class="note">{{ strings.errors?.not_found || t('error') }}</p>
    </template>

    <template v-else>
      <div ref="listEl" class="chat-feed" @scroll.passive="onScroll">
        <div v-if="hasMore" class="chat-more">
          <button type="button" class="link-btn" @click="loadMore">{{ strings.load_more }}</button>
        </div>

        <div v-if="!messages.length" class="chat-empty">{{ strings.greeting }}</div>

        <article
          v-for="m in messages"
          :id="`chat-msg-${m.id}`"
          :key="m.id"
          class="chat-msg"
          :class="{ pending: m.pending, direct: m.direct }"
          @click="onMessageClick(m, $event)"
        >
          <div class="chat-msg-head">
            <span class="chat-avatar" :style="{ background: avatarColor(m) }">{{ initial(m) }}</span>
            <b class="chat-msg-nick">{{ m.author?.nickname }}</b>
            <span v-if="m.author?.flag" class="chat-msg-flag">{{ m.author.flag }}</span>
            <span v-if="roleLabel(m.author)" class="chat-role">{{ roleLabel(m.author) }}</span>
            <time class="chat-time">{{ formatTime(m.created_at) }}</time>
            <span v-if="m.edited_at" class="chat-edited">{{ strings.edited }}</span>
          </div>

          <div v-if="m.reply_to" class="chat-reply-quote">
            <b>{{ m.reply_to.author }}</b>
            <span>{{ m.reply_to.unavailable ? strings.direct : m.reply_to.text }}</span>
          </div>

          <div class="chat-body" :lang="m.lang" dir="auto" @click="onBodyClick">
            <div v-if="translations[m.id] && !showOriginal[m.id]" v-html="translations[m.id]"></div>
            <div v-else v-html="m.body_html"></div>
          </div>

          <div v-if="m.pending" class="chat-msg-status">{{ strings.pending }}</div>
          <div v-else-if="m.direct" class="chat-msg-status">{{ strings.direct }}</div>

          <div v-if="m.reactions && Object.keys(m.reactions).length" class="chat-reactions">
            <button
              v-for="(count, emoji) in m.reactions"
              :key="emoji"
              type="button"
              class="chat-reaction"
              :disabled="!m.can?.react"
              @click.stop="onReactionFor(m, emoji)"
            >{{ emoji }} {{ count }}</button>
          </div>
        </article>
      </div>

      <form class="chat-composer" @submit.prevent="send">
        <div v-if="editing" class="chat-reply-bar">
          <span>{{ strings.editing }}: <b>{{ editing.author?.nickname }}</b></span>
          <button type="button" class="chat-cancel" @click="cancelEdit" :aria-label="strings.cancel">×</button>
        </div>
        <div v-else-if="replyTo" class="chat-reply-bar">
          <span>{{ strings.replying_to }} <b>{{ replyTo.author?.nickname }}</b></span>
          <button type="button" class="chat-cancel" @click="replyTo = null" :aria-label="strings.cancel">×</button>
        </div>

        <div v-if="room && room.can_post === false" class="chat-notice">
          {{ room.posting_closed ? (member?.staff ? strings.closed_staff : strings.closed) : (strings.errors?.forbidden || strings.errors?.['banned']) }}
        </div>
        <div v-else-if="member && !member.verified" class="chat-guest-hint">
          {{ strings.guest_hint }}
          <button type="button" class="link-btn" @click="goLogin">{{ strings.login }}</button>
        </div>

        <div v-if="room?.can_post !== false" class="chat-input-row">
          <textarea
            ref="composerEl"
            v-model="text"
            class="chat-input"
            rows="1"
            maxlength="4000"
            :placeholder="`${strings.send}…`"
            :disabled="sending || (!editing && waitLeft > 0)"
            @input="autoGrow"
          ></textarea>
          <button type="submit" class="chat-send" :disabled="!canSend" :aria-label="strings.send">
            <svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true">
              <path d="M2 21l21-9L2 3v7l15 2-15 2z" fill="currentColor"></path>
            </svg>
          </button>
        </div>

        <div v-if="waitLeft > 0 && !editing" class="chat-wait">{{ strings.wait }} {{ waitText(waitLeft) }}</div>
        <div v-if="!online" class="chat-wait">{{ t('offline') }}</div>
        <div v-if="sending" class="chat-wait">{{ t('loading') }}</div>
      </form>
    </template>

    <ActionSheet
      v-if="sheet"
      :preview="sheetPreview"
      :actions="messageActions"
      @action="onMessageAction"
      @close="sheet = null"
    >
      <template #top>
        <div v-if="sheet.can?.react" class="sheet-reactions">
          <button
            v-for="emoji in CHAT_EMOJIS"
            :key="emoji"
            type="button"
            class="sheet-reaction"
            :class="{ active: (sheet.my_reactions || []).includes(emoji) }"
            :aria-label="`${strings.react} ${emoji}`"
            @click="onSheetReaction(emoji)"
          >{{ emoji }}</button>
        </div>
      </template>
    </ActionSheet>
  </div>
</template>
