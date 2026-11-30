// Настройки пользователя (на устройстве, в localStorage — это удобства, а не данные)
import { reactive, watch } from 'vue'
import { Capacitor, SystemBars } from '@capacitor/core'
import { uiLang } from './i18n.js'
import { bibForLocale } from './config.js'

const KEY = 'settings'

function load() {
  try { return JSON.parse(localStorage.getItem(KEY) || '{}') } catch { return {} }
}

export const settings = reactive({
  bible: bibForLocale(uiLang.value),
  pagesLang: uiLang.value,
  fontSize: 18,
  theme: 'auto',
  jpBoxOrthodox: false, // jp-box: калька с традиционной лексикой 「正教」
  furiganaOff: false, // скрыть фуригану (как кнопка в text-bar на сайте)
  lastRead: null, // {tr, book, chapter}
  lastPage: null, // {lang, path}
  activeNoteId: null, // заметка, в которую добавляются цитаты и стихи
  ...load(),
})

watch(settings, () => {
  try { localStorage.setItem(KEY, JSON.stringify(settings)) } catch {}
}, { deep: true })

// Иконки статус-бара под цвет темы приложения, а не системной темы.
function updateSystemBars() {
  if (!Capacitor.isNativePlatform()) return
  const dark = settings.theme === 'dark'
    || (settings.theme === 'auto' && window.matchMedia?.('(prefers-color-scheme: dark)').matches)
  SystemBars.setStyle({ style: dark ? 'DARK' : 'LIGHT' }).catch(() => {})
}

export function applyTheme() {
  const root = document.documentElement
  if (settings.theme === 'auto') root.removeAttribute('data-theme')
  else root.setAttribute('data-theme', settings.theme)
  root.style.setProperty('--text-size', `${settings.fontSize}px`)
  updateSystemBars()
}

watch(() => [settings.theme, settings.fontSize], applyTheme)

if (typeof window !== 'undefined' && window.matchMedia) {
  const scheme = window.matchMedia('(prefers-color-scheme: dark)')
  const onSchemeChange = () => {
    if (settings.theme === 'auto') updateSystemBars()
  }
  if (scheme.addEventListener) scheme.addEventListener('change', onSchemeChange)
  else scheme.addListener?.(onSchemeChange)
}
