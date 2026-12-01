// Чистые помощники чата: документ сообщения и адрес WebSocket.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { buildDoc, wsUrl, unreadTotal, CHAT_EMOJIS } from '../src/lib/chat-format.js'

test('buildDoc: строки становятся абзацами, пустая — пустым абзацем', () => {
  const doc = buildDoc('первая\n\nтретья')
  assert.equal(doc.type, 'doc')
  assert.equal(doc.content.length, 3)
  assert.deepEqual(doc.content[0], { type: 'paragraph', content: [{ type: 'text', text: 'первая' }] })
  assert.deepEqual(doc.content[1], { type: 'paragraph' })
  assert.equal(doc.content[2].content[0].text, 'третья')
})

test('buildDoc: CRLF нормализуется', () => {
  const doc = buildDoc('a\r\nb')
  assert.equal(doc.content.length, 2)
  assert.equal(doc.content[1].content[0].text, 'b')
})

test('wsUrl: https → wss и тикет кодируется', () => {
  assert.equal(
    wsUrl('https://bibleox.com', 'a b'),
    'wss://bibleox.com/cable?ticket=a%20b'
  )
  assert.equal(
    wsUrl('https://5.253.30.241', 'x'),
    'wss://5.253.30.241/cable?ticket=x'
  )
})

test('wsUrl: пустая база (dev через прокси) не ломает адрес', () => {
  assert.equal(wsUrl('', 't'), '/cable?ticket=t')
})

test('unreadTotal суммирует комнаты', () => {
  assert.equal(unreadTotal([{ count: 2 }, { count: 3 }]), 5)
  assert.equal(unreadTotal([]), 0)
  assert.equal(unreadTotal(null), 0)
})

test('набор реакций совпадает с серверным', () => {
  assert.deepEqual(CHAT_EMOJIS, ['👍', '❤️', '🙏', '😊', '🤔', '😢'])
})
