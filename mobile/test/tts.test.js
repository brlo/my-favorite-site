// Фразы объявления цитат/ссылок и языковые теги для синтезатора.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { phrasesFor, tagFor } from '../src/lib/tts-phrases.js'

test('фразы берутся по языку текста, есть алиасы', () => {
  assert.equal(phrasesFor('ru').quoteStart, 'Цитата.')
  assert.equal(phrasesFor('ru').quoteEnd, 'Конец цитаты.')
  assert.equal(phrasesFor('ru').link, 'ссылка')
  assert.equal(phrasesFor('cu').quoteStart, 'Цитата.')
  assert.equal(phrasesFor('xx').quoteStart, 'Quote.')
})

test('языковые теги BCP 47 для синтезатора', () => {
  assert.equal(tagFor('ru'), 'ru-RU')
  assert.equal(tagFor('cu'), 'ru-RU')
  assert.equal(tagFor('la'), 'it-IT')
  assert.equal(tagFor('grc'), 'el-GR')
  assert.equal(tagFor('zh-Hans'), 'zh-CN')
})
