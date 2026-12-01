// WebSocket ActionCable для чата.
//
// Приложение живёт на https://localhost, поэтому cookie сайта не годятся:
// перед каждым подключением берём короткоживущий тикет и передаём его
// в адресе /cable. Если сокет не поднялся, экран чата переходит на polling.
import { route } from './route.js'
import { online } from './net.js'
import { getCableTicket } from './chat.js'
import { wsUrl } from './chat-format.js'

const CONFIRM_TIMEOUT = 8000
const MAX_DELAY = 30000

export class ChatSocket {
  constructor({ roomId, onEvent, onStatus }) {
    this.roomId = roomId
    this.onEvent = onEvent
    this.onStatus = onStatus
    this.attempts = 0
    this.closed = false
    this.ws = null
    this.confirmTimer = null
    this.reconnectTimer = null
    this.statusValue = 'idle'
    this.connecting = false
    this.lastMessageAt = 0
    this.watchdog = null
  }

  connect() {
    if (this.closed) return
    if (!online.value) {
      this.setStatus('offline')
      return
    }
    if (this.ws && (this.ws.readyState === WebSocket.CONNECTING || this.ws.readyState === WebSocket.OPEN)) return
    if (this.connecting) return

    this.connecting = true
    this.setStatus('connecting')
    clearTimeout(this.reconnectTimer)

    getCableTicket()
      .then((ticket) => {
        this.connecting = false
        if (this.closed) return
        if (!ticket) throw new Error('no ticket')
        const ws = new WebSocket(wsUrl(route.base, ticket))
        this.ws = ws

        this.confirmTimer = setTimeout(() => {
          if (this.statusValue !== 'connected') {
            try { ws.close() } catch {}
          }
        }, CONFIRM_TIMEOUT)

        ws.onopen = () => {
          if (this.closed) return
          const identifier = JSON.stringify({ channel: 'ChatChannel', room_id: this.roomId })
          ws.send(JSON.stringify({ command: 'subscribe', identifier }))
        }
        ws.onmessage = (event) => {
          this.lastMessageAt = Date.now()
          this.handleMessage(event.data)
        }
        ws.onerror = () => {}
        ws.onclose = () => this.handleClose()
      })
      .catch(() => {
        this.connecting = false
        if (this.closed) return
        this.setStatus('polling')
        this.scheduleReconnect()
      })
  }

  handleMessage(raw) {
    let data
    try { data = JSON.parse(raw) } catch { return }

    if (data.type === 'confirm_subscription') {
      clearTimeout(this.confirmTimer)
      this.attempts = 0
      this.setStatus('connected')
      this.startWatchdog()
      return
    }
    if (data.type === 'reject_subscription') {
      try { this.ws?.close() } catch {}
      return
    }
    if (data.type === 'ping' || data.type === 'welcome') return
    if (data.message) this.onEvent?.(data.message)
  }

  startWatchdog() {
    clearInterval(this.watchdog)
    this.lastMessageAt = Date.now()
    this.watchdog = setInterval(() => {
      if (this.statusValue !== 'connected') return
      if (Date.now() - this.lastMessageAt > 45000) {
        try { this.ws?.close() } catch {}
      }
    }, 15000)
  }

  handleClose() {
    if (this.closed) return
    clearTimeout(this.confirmTimer)
    clearInterval(this.watchdog)
    this.ws = null
    this.setStatus('polling')
    this.scheduleReconnect()
  }

  scheduleReconnect() {
    if (this.closed) return
    clearTimeout(this.reconnectTimer)
    this.attempts = Math.min(this.attempts + 1, 6)
    const delay = Math.min(1000 * 2 ** (this.attempts - 1), MAX_DELAY)
    this.reconnectTimer = setTimeout(() => this.connect(), delay)
  }

  disconnect() {
    this.closed = true
    this.connecting = false
    this.lastMessageAt = 0
    this.watchdog = null
    clearTimeout(this.confirmTimer)
    clearTimeout(this.reconnectTimer)
    const ws = this.ws
    this.ws = null
    if (ws) {
      ws.onopen = ws.onmessage = ws.onerror = ws.onclose = null
      try { ws.close() } catch {}
    }
    this.setStatus('idle')
  }

  setStatus(status) {
    this.statusValue = status
    this.onStatus?.(status)
  }
}
