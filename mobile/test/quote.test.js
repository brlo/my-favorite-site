// Формирование текста для заметки: кавычки, источник цитаты, стих со ссылкой.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { quoteAround, formatQuote, formatVerse, formatVerseAddress, joinVerseGroups } from '../src/lib/quote.js'

test('кавычки не дублируются, если цитата уже в кавычках', () => {
  assert.equal(quoteAround('«Уже в кавычках»'), '«Уже в кавычках»')
  assert.equal(quoteAround('"Уже в кавычках"'), '"Уже в кавычках"')
  assert.equal(quoteAround('“Уже в кавычках”'), '“Уже в кавычках”')
  assert.equal(quoteAround('Текст без кавычек'), '«Текст без кавычек»')
  assert.equal(quoteAround('   '), '')
})

test('пунктуация не прилипает к кавычкам', () => {
  assert.equal(quoteAround(' , Текст. '), '«Текст»')
  assert.equal(quoteAround('«, Текст.»'), '«Текст»')
  assert.equal(quoteAround('«Текст».'), '«Текст»')
  assert.equal(quoteAround('"Текст,"'), '"Текст"')
  assert.equal(quoteAround('«Что?»'), '«Что?»')
  assert.equal(quoteAround('«Текст!»'), '«Текст!»')
  assert.equal(quoteAround('«Текст…»'), '«Текст…»')
})

test('цитата с источником и без', () => {
  assert.equal(
    formatQuote('Текст', { name: 'О Крещении', url: 'https://azbyka.ru/x' }),
    '«Текст»\n\n— О Крещении: https://azbyka.ru/x',
  )
  assert.equal(
    formatQuote('Текст', { name: 'Фрагменты, 33', url: null }),
    '«Текст»\n\n— Фрагменты, 33',
  )
  assert.equal(formatQuote('Текст', null), '«Текст»')
})

test('стих: адрес в скобках, без ссылки и перевода', () => {
  assert.equal(formatVerse('Текст стиха', 'Ин. 3:16'), '«Текст стиха» (Ин. 3:16)')
  assert.equal(
    formatVerse('Слова цитаты', 'Мф. 15:1,3-5'),
    '«Слова цитаты» (Мф. 15:1,3-5)',
  )
  assert.equal(formatVerse('«Уже в кавычках»', 'Ин. 3:16'), '«Уже в кавычках» (Ин. 3:16)')
})

test('адрес стихов: книга с точкой, глава один раз, диапазоны через запятую', () => {
  assert.equal(formatVerseAddress('Еф', 1, [[1], [3]]), 'Еф. 1:1,3')
  assert.equal(formatVerseAddress('Еф', 1, [[1, 2, 3]]), 'Еф. 1:1-3')
  assert.equal(formatVerseAddress('Ин', 3, [[16]]), 'Ин. 3:16')
  assert.equal(formatVerseAddress('Еф.', 1, [[1], [3, 4]]), 'Еф. 1:1,3-4')
})

test('пропуск между стихами обозначается <...>', () => {
  assert.equal(joinVerseGroups([['раз'], ['три']]), 'раз <...> три')
  assert.equal(joinVerseGroups([['раз', 'два'], ['четыре']]), 'раз два <...> четыре')
})
