import { ref } from 'vue'
import {
  DICT, LOCALES, LOCALE_NAMES, RTL_LOCALES, detectLocale, isRtl, resolveLocale,
} from './i18n-core.js'

export { DICT, LOCALES, LOCALE_NAMES, RTL_LOCALES, isRtl, resolveLocale }

const STORAGE_KEY = 'ui_lang'

// Языки для <select> в настройках: код → нативное название.
export const UI_LANGS = LOCALE_NAMES

export function savedUiLang() {
  try {
    return localStorage.getItem(STORAGE_KEY)
  } catch {
    return null
  }
}

function browserLanguages() {
  if (typeof navigator === 'undefined') return []
  const list = Array.isArray(navigator.languages) ? navigator.languages : []
  return navigator.language ? [navigator.language, ...list] : list
}

// Сохранённый выбор важнее локали устройства; иначе — первый поддерживаемый
// язык из navigator.languages, иначе en.
export function detect() {
  const saved = savedUiLang()
  if (saved && resolveLocale(saved)) return detectLocale(null, saved)
  for (const tag of browserLanguages()) {
    const loc = resolveLocale(tag)
    if (loc) return loc
  }
  return 'en'
}

export const uiLang = ref(detect())

// Первый запуск — когда выбора ещё нет (или он битый).
export function isFirstRun() {
  const saved = savedUiLang()
  return !saved || !resolveLocale(saved)
}

// Ставит lang и dir на <html>, как ui_direction на сайте. Контент при этом
// может иметь собственное направление (dir у статей, глав и карточек).
export function applyUiDirection(lang = uiLang.value) {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.lang = lang
  root.dir = isRtl(lang) ? 'rtl' : 'ltr'
}

export function setUiLang(lang) {
  const next = resolveLocale(lang)
  if (!next) return false
  uiLang.value = next
  try {
    localStorage.setItem(STORAGE_KEY, next)
  } catch {}
  applyUiDirection(next)
  return true
}

export function t(key) {
  return DICT[uiLang.value]?.[key] ?? DICT.en[key] ?? DICT.ru[key] ?? key
}

// Направление интерфейса нужно выставить до первого рендера.
applyUiDirection()
