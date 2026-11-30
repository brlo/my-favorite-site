// Формирование текста для заметки: кавычки, источник цитаты, стих со ссылкой.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { quoteAround, formatQuote, formatVerse } from '../src/lib/quote.js'

test('кавычки не дублируются, если цитата уже в кавычках', () => {
  assert.equal(quoteAround('«Уже в кавычках»'), '«Уже в кавычках»')
  assert.equal(quoteAround('"Уже в кавычках"'), '"Уже в кавычках"')
  assert.equal(quoteAround('“Уже в кавычках”'), '“Уже в кавычках”')
  assert.equal(quoteAround('Текст без кавычек'), '«Текст без кавычек»')
  assert.equal(quoteAround('   '), '')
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

test('стих: ссылка без названия перевода', () => {
  assert.equal(
    formatVerse('Текст стиха', 'Ин. 3:16', 'https://bibleox.com/ru/ru/in/3#L16'),
    '«Текст стиха»\n\n— Ин. 3:16: https://bibleox.com/ru/ru/in/3#L16',
  )
  assert.equal(formatVerse('Текст стиха', 'Ин. 3:16'), '«Текст стиха»\n\n— Ин. 3:16')
  assert.equal(formatVerse('«Уже в кавычках»', 'Ин. 3:16', 'https://x'), '«Уже в кавычках»\n\n— Ин. 3:16: https://x')
})
