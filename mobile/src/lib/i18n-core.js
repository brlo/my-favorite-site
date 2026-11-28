// Языки интерфейса приложения: словари, определение языка, RTL.
// Модуль без Vue и DOM — его можно тестировать в node (см. test/i18n.test.js).
import ar from './locales/ar.js'
import de from './locales/de.js'
import el from './locales/el.js'
import en from './locales/en.js'
import es from './locales/es.js'
import fa from './locales/fa.js'
import fr from './locales/fr.js'
import grc from './locales/grc.js'
import he from './locales/he.js'
import hi from './locales/hi.js'
import hy from './locales/hy.js'
import it from './locales/it.js'
import ja from './locales/ja.js'
import ko from './locales/ko.js'
import la from './locales/la.js'
import ru from './locales/ru.js'
import sr from './locales/sr.js'
import sw from './locales/sw.js'
import tk from './locales/tk.js'
import tr from './locales/tr.js'
import uz from './locales/uz.js'
import vi from './locales/vi.js'
import zhHans from './locales/zh-Hans.js'
import zhHant from './locales/zh-Hant.js'

export const DICT = {
  ar, hy, vi, de, en, es, fr, el, he, hi, fa, it, ja, sw, ko, sr, ru, tk, tr, uz,
  'zh-Hans': zhHans, 'zh-Hant': zhHant,
  la, grc,
}

// Порядок и состав — как ALL_LOCALES в config/initializers/constants.rb.
export const LOCALES = Object.keys(DICT)

// Как RTL_LOCALES на сайте. Для них интерфейс рендерим с dir="rtl".
export const RTL_LOCALES = ['ar', 'fa', 'he']

// Нативные названия — для диалога первого запуска и настроек (без флагов).
export const LOCALE_NAMES = {
  ar: 'العربية',
  hy: 'Հայերեն',
  vi: 'Tiếng Việt',
  de: 'Deutsch',
  en: 'English',
  es: 'Español',
  fr: 'Français',
  el: 'Ελληνικά',
  he: 'עברית',
  hi: 'हिन्दी',
  fa: 'فارسی',
  it: 'Italiano',
  ja: '日本語',
  sw: 'Kiswahili',
  ko: '한국어',
  sr: 'Српски',
  ru: 'Русский',
  tk: 'Türkmen dili',
  tr: 'Türkçe',
  uz: 'Oʻzbekcha',
  'zh-Hans': '简体中文',
  'zh-Hant': '繁體中文',
  la: 'Latina',
  grc: 'Ἀρχαία Ἑλληνική',
}

// Языки, которых нет среди ALL_LOCALES, но которые раньше получали русский
// интерфейс (uk/be/kk) или имеют устаревший код (iw — иврит).
const LANG_ALIASES = {
  uk: 'ru',
  be: 'ru',
  kk: 'ru',
  iw: 'he',
}

export function isRtl(lang) {
  return RTL_LOCALES.includes(lang)
}

// «zh_Hant_TW» / «ZH-hant-tw» → «zh-hant-tw».
export function normalizeTag(tag) {
  return String(tag ?? '').trim().replace(/_/g, '-').toLowerCase()
}

// Тег BCP 47 → поддерживаемая локаль или null (без подстановки en).
// Точное совпадение → китайская графика → базовый код → известные синонимы.
export function resolveLocale(tag) {
  const t = normalizeTag(tag)
  if (!t) return null

  const exact = LOCALES.find((l) => l.toLowerCase() === t)
  if (exact) return exact

  if (t === 'zh' || t.startsWith('zh-')) {
    if (t.includes('hant') || /-(tw|hk|mo)(-|$)/.test(t)) return 'zh-Hant'
    if (t.includes('hans') || /-(cn|sg|my)(-|$)/.test(t)) return 'zh-Hans'
    return 'zh-Hans'
  }

  const base = t.split('-')[0]
  const byBase = LOCALES.find((l) => l.toLowerCase() === base)
  if (byBase) return byBase
  return LANG_ALIASES[base] ?? null
}

// Язык по локали устройства с учётом сохранённого выбора. Всегда возвращает
// поддерживаемую локаль: незнакомый тег (pt-BR) → en.
export function detectLocale(tag, saved) {
  const fromSaved = saved ? resolveLocale(saved) : null
  if (fromSaved) return fromSaved
  return resolveLocale(tag) ?? 'en'
}
