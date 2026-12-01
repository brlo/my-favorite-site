// Чистые помощники чата: их можно проверить обычными тестами.
export const CHAT_EMOJIS = ['👍', '❤️', '🙏', '😊', '🤔', '😢']

// Текст из textarea → документ TipTap. Сервер сам проверит разметку и длину.
export function buildDoc(text) {
  const lines = String(text ?? '').replace(/\r\n?/g, '\n').split('\n')
  const content = lines.map((line) => (
    line ? { type: 'paragraph', content: [{ type: 'text', text: line }] } : { type: 'paragraph' }
  ))
  return { type: 'doc', content }
}

// wss://<текущий маршрут>/cable?ticket=... — приложение не может положиться
// на cookie, поэтому несёт короткоживущий тикет в адресе.
export function wsUrl(base, ticket) {
  const suffix = `/cable?ticket=${encodeURIComponent(ticket)}`
  const value = String(base || '')
  if (!value) {
    // Разработка в браузере: API_BASE пустой, WS идёт через прокси Vite.
    if (typeof location === 'undefined') return suffix
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:'
    return `${proto}//${location.host}${suffix}`
  }
  const root = value.replace(/^https:/, 'wss:').replace(/^http:/, 'ws:')
  return `${root}${suffix}`
}

export function unreadTotal(rooms) {
  return (Array.isArray(rooms) ? rooms : []).reduce((sum, room) => sum + (Number(room?.count) || 0), 0)
}
