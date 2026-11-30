// Нарезка речи на куски для нативного синтезатора.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chunkSegments, MAX_CHUNK } from '../src/lib/tts-chunks.js'

test('короткие куски склеиваются, пустых нет', () => {
  const chunks = chunkSegments(['Цитата.', 'Текст цитаты.', 'Конец цитаты.'])
  assert.equal(chunks.length, 1)
  assert.equal(chunks[0], 'Цитата. Текст цитаты. Конец цитаты.')
})

test('длинный текст режется не длиннее лимита', () => {
  const text = Array.from({ length: 400 }, (_, i) => `слово${i}.`).join(' ')
  const chunks = chunkSegments([text])
  assert.ok(chunks.length > 1)
  for (const chunk of chunks) {
    assert.ok(chunk.length <= MAX_CHUNK, `кусок ${chunk.length} > ${MAX_CHUNK}`)
    assert.ok(chunk.trim())
  }
  assert.ok(chunks.join(' ').includes('слово399.'))
})

test('текст без знаков препинания тоже режется', () => {
  const text = Array.from({ length: 900 }, (_, i) => `word${i}`).join(' ')
  const chunks = chunkSegments([text])
  assert.ok(chunks.length > 1)
  for (const chunk of chunks) assert.ok(chunk.length <= MAX_CHUNK)
})
