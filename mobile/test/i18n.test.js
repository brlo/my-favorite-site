// Полнота словаря и определение языка интерфейса.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import {
  DICT, LOCALES, LOCALE_NAMES, RTL_LOCALES, isRtl, normalizeTag, resolveLocale, detectLocale,
} from '../src/lib/i18n-core.js'

// Сверяем список с сервером: ALL_LOCALES и RTL_LOCALES — эталон (24 языка).
const CONSTANTS = readFileSync(new URL('../../config/initializers/constants.rb', import.meta.url), 'utf8')
const serverLocales = [...CONSTANTS.match(/ALL_LOCALES = \{(.*?)\n\}/s)[1].matchAll(/^\s*'([^']+)'\s*=>/gm)].map((m) => m[1])
const serverRtl = CONSTANTS.match(/RTL_LOCALES = %w\[([^\]]+)\]\.freeze/)[1].split(/\s+/)

const KEYS = Object.keys(DICT.en)

test('24 языка и тот же порядок, что ALL_LOCALES на сайте', () => {
  assert.equal(LOCALES.length, 24)
  assert.deepEqual(LOCALES, serverLocales)
})

test('в каждом языке есть все ключи, значения — непустые строки', () => {
  assert.equal(KEYS.length, 125)
  for (const loc of LOCALES) {
    const dict = DICT[loc]
    assert.ok(dict, `нет словаря ${loc}`)
    assert.deepEqual(Object.keys(dict), KEYS, `набор/порядок ключей ${loc}`)
    for (const key of KEYS) {
      assert.equal(typeof dict[key], 'string', `${loc}.${key} — не строка`)
      assert.ok(dict[key].trim(), `${loc}.${key} — пустая строка`)
    }
  }
})

test('нативные названия есть для всех 24 языков', () => {
  assert.deepEqual(Object.keys(LOCALE_NAMES).sort(), [...LOCALES].sort())
  for (const loc of LOCALES) {
    assert.ok(LOCALE_NAMES[loc].trim(), `пустое название ${loc}`)
  }
})

test('RTL-список совпадает с сайтовым', () => {
  assert.deepEqual(RTL_LOCALES, serverRtl)
  assert.deepEqual([...RTL_LOCALES].sort(), ['ar', 'fa', 'he'])
  for (const loc of LOCALES) assert.equal(isRtl(loc), RTL_LOCALES.includes(loc))
})

test('normalizeTag приводит регистр и подчёркивания', () => {
  assert.equal(normalizeTag(' ZH_hant_TW '), 'zh-hant-tw')
  assert.equal(normalizeTag(null), '')
})

test('resolveLocale: точное совпадение, китайская графика, базовый код', () => {
  const cases = {
    ru: 'ru',
    'ru-RU': 'ru',
    'en-US': 'en',
    'de-AT': 'de',
    'es-419': 'es',
    'ar-EG': 'ar',
    'sr-Latn-RS': 'sr',
    'zh-Hant-TW': 'zh-Hant',
    'zh-Hans-CN': 'zh-Hans',
    'zh-TW': 'zh-Hant',
    'zh-HK': 'zh-Hant',
    'zh-CN': 'zh-Hans',
    zh: 'zh-Hans',
    'ZH_hant_tw': 'zh-Hant',
    'pt-BR': null,
    'ja-JP': 'ja',
    'ko-KR': 'ko',
    'grc-GR': 'grc',
  }
  for (const [tag, expected] of Object.entries(cases)) {
    assert.equal(resolveLocale(tag), expected, tag)
  }
})

test('resolveLocale: прежние русские алиасы и устаревший код иврита', () => {
  assert.equal(resolveLocale('uk-UA'), 'ru')
  assert.equal(resolveLocale('be'), 'ru')
  assert.equal(resolveLocale('kk-KZ'), 'ru')
  assert.equal(resolveLocale('iw'), 'he')
})

test('detectLocale: сохранённый выбор важнее локали устройства', () => {
  assert.equal(detectLocale('de-DE', 'ar'), 'ar')
  assert.equal(detectLocale('de-DE', 'pt-BR'), 'de')
  assert.equal(detectLocale('zh-Hant-TW', 'ru'), 'ru')
})

test('detectLocale: незнакомый язык → en, китайские теги — по графике', () => {
  assert.equal(detectLocale('pt-BR'), 'en')
  assert.equal(detectLocale('zh-Hant-TW'), 'zh-Hant')
  assert.equal(detectLocale('zh-Hans-CN'), 'zh-Hans')
  assert.equal(detectLocale(''), 'en')
  assert.equal(detectLocale(undefined), 'en')
})

test('i18n.js: первый запуск, сохранение выбора и t()', async () => {
  const store = new Map()
  globalThis.localStorage = {
    getItem: (k) => (store.has(k) ? store.get(k) : null),
    setItem: (k, v) => store.set(k, String(v)),
  }
  try {
    const i18n = await import('../src/lib/i18n.js')
    assert.equal(i18n.isFirstRun(), true)
    assert.equal(i18n.setUiLang('ar'), true)
    assert.equal(store.get('ui_lang'), 'ar')
    assert.equal(i18n.uiLang.value, 'ar')
    assert.equal(i18n.isFirstRun(), false)
    assert.equal(i18n.t('settings'), DICT.ar.settings)
    assert.equal(i18n.t('нет_такого_ключа'), 'нет_такого_ключа')
    assert.equal(i18n.setUiLang('pt-BR'), false)
    assert.equal(i18n.uiLang.value, 'ar')
  } finally {
    delete globalThis.localStorage
  }
})
