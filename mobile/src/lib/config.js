import { RTL_LOCALES } from './i18n-core.js'

// Адрес сайта. В разработке пусто — запросы идут через прокси vite.
export const API_BASE = import.meta.env?.VITE_API_BASE ?? 'https://bibleox.com'

// Резервные адреса на случай, если основной домен блокируют.
// Шлюз отдаёт тот же сайт и API по тем же путям, а статику
// res.bibleox.com — под префиксом /__res.
// В dev-сборке с явным VITE_API_BASE (телефон в той же wi-fi) шлюзы не нужны:
// недоступный локальный сервер не должен уводить приложение на прод-шлюз.
// Явно заданный VITE_API_BASE (в том числе пустой для dev-прокси) отключает шлюзы.
const IS_CUSTOM_BASE = import.meta.env?.VITE_API_BASE !== undefined

export const GATEWAYS = IS_CUSTOM_BASE ? [] : [
  // Шлюз в Индии: свой IP и свой сертификат, не зависит от Cloudflare.
  { id: 'in', base: 'https://in.bibleox.com', res: '/__res' },
  // Тот же шлюз по IP: нужен, когда не резолвится или подменяется домен.
  // Сертификат Let's Encrypt выпущен прямо на IP, проверка TLS проходит.
  { id: 'in-ip', base: 'https://5.253.30.241', res: '/__res' },
  // Cloudflare — последним: в части сетей (например, в РФ) CF режут,
  // и тогда он виснет на больших ответах. Нужен только на случай,
  // если недоступен сам индийский сервер.
  { id: 'cf', base: 'https://cdn.bibleox.com', res: '/__res' },
]

// Хосты, ссылки на которые открываем внутри приложения
export const SITE_HOSTS = ['bibleox.com', 'www.bibleox.com', 'localhost']
try {
  if (API_BASE) SITE_HOSTS.push(new URL(API_BASE).hostname)
} catch {}
for (const g of GATEWAYS) {
  try {
    SITE_HOSTS.push(new URL(g.base).hostname)
  } catch {}
}

// Как часто синхронизироваться в фоне (мс)
export const SYNC_INTERVAL = 10 * 60 * 1000

// Какой перевод Библии открывать для языка интерфейса/материалов
// (зеркало LOCALE_TO_BIB_LANG из config/initializers/constants.rb).
const LOCALE_TO_BIB = {
  ru: 'ru', sr: 'ru', tk: 'ru', uz: 'ru', uk: 'ru', be: 'ru', kk: 'ru',
  en: 'eng-nkjv', he: 'heb-osm', el: 'gr-lxx-byz', grc: 'gr-lxx-byz',
  ja: 'jp-ni', 'zh-Hans': 'cn-cuv', 'zh-Hant': 'cn-cuvt', de: 'ge-sch', ar: 'arab-avd',
  fr: 'fr-lsg', ko: 'ko-nkrv', hi: 'hi-ov',
  la: 'eng-nkjv', es: 'eng-nkjv', fa: 'eng-nkjv', it: 'eng-nkjv',
  sw: 'eng-nkjv', tr: 'eng-nkjv', vi: 'eng-nkjv', hy: 'eng-nkjv',
}
export const bibForLocale = (loc) => LOCALE_TO_BIB[loc] || 'eng-nkjv'

// Язык статей-комментариев к стихам для перевода (как BIB_LANG_TO_LOCALE на сервере)
const BIB_TO_LOCALE = {
  ru: 'ru', 'csl-ru': 'ru', 'csl-pnm': 'ru', 'en-nrsv': 'en', 'eng-nkjv': 'en',
  'heb-osm': 'he', 'gr-lxx-byz': 'el', 'jp-ni': 'ja', 'jp-joc': 'ja', 'jp-box': 'ja', 'cn-sb': 'zh-Hans', 'cn-sbt': 'zh-Hant',
  'cn-cuv': 'zh-Hans', 'cn-cuvt': 'zh-Hant',
  'ge-sch': 'de', 'arab-avd': 'ar', 'ko-nkrv': 'ko', 'hi-ov': 'hi', 'fr-lsg': 'fr',
}
export const localeForBib = (tr) => BIB_TO_LOCALE[tr] || 'en'

// Подстрочники оффлайн недоступны — открываем основной перевод
export const INTERLINEAR_FALLBACK = { 'gr-ru': 'ru', 'gr-en': 'eng-nkjv', 'gr-jp': 'jp-ni' }

export const RTL_BIBS = ['heb-osm', 'arab-avd']
// Единый список RTL-языков — как RTL_LOCALES на сайте
export const RTL_LANGS = RTL_LOCALES

// CSS-класс шрифта для перевода (как font_classes на сервере)
export function bibFontClass(tr) {
  if (tr === 'csl-pnm') return 'csl'
  if (['jp-ni', 'jp-joc', 'jp-box', 'arab-avd', 'cn-sb', 'cn-sbt', 'cn-cuv', 'cn-cuvt', 'ko-nkrv', 'heb-osm'].includes(tr)) return 'text-detailed'
  return ''
}
