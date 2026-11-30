// Текст для заметки: цитата с источником и стих со ссылкой.
// Чистые форматтеры (formatQuote/formatVerse) тестируются в node;
// работа с DOM нужна только для чтения цитаты со страницы.

const QUOTE_MARKS = /^[«»"“”„‟「」『』'‚’]/

const BLOCK_TAGS = new Set([
  'P', 'DIV', 'LI', 'UL', 'OL', 'H1', 'H2', 'H3', 'H4', 'H5', 'H6',
  'BLOCKQUOTE', 'TR', 'TABLE', 'FIGURE', 'FIGCAPTION',
])

const SKIP_TAGS = new Set(['SCRIPT', 'STYLE', 'BUTTON', 'RT', 'RP'])

function rubyText(node) {
  const reading = node.querySelector('rt')?.textContent.trim() || ''
  const base = Array.from(node.childNodes)
    .filter((child) => !(child.nodeType === 1 && ['RT', 'RP'].includes(child.tagName)))
    .map((child) => nodeText(child))
    .join('')
  return reading ? `${base}[${reading}]` : base
}

// Текст узла с переносами между блоками и фуриганой (漢字[かんじ]).
export function nodeText(node) {
  if (!node) return ''
  if (node.nodeType === 3) return node.nodeValue
  if (node.nodeType !== 1) return ''
  if (SKIP_TAGS.has(node.tagName)) return ''
  if (node.tagName === 'BR') return '\n'
  if (node.tagName === 'RUBY') return rubyText(node)

  const inner = Array.from(node.childNodes).map((child) => nodeText(child)).join('')
  return BLOCK_TAGS.has(node.tagName) ? `\n${inner}\n` : inner
}

export function cleanText(text) {
  return String(text || '')
    .replace(/[ \t\u00A0]+/g, ' ')
    .replace(/ *\n */g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim()
}

// Пунктуация, которая не должна прилипать к кавычкам изнутри.
// В конце сохраняем ? ! … — это часть цитаты, а не случайная пунктуация.
function trimOuter(value) {
  return value.replace(/^[\s.,;:!?…—–-]+/, '').replace(/[\s.,;:—–-]+$/, '')
}

function trimInside(value) {
  return value
    .replace(/^([«»"“”„‟「」『』])[\s.,;:!?…—–-]+/, '$1')
    .replace(/([\s.,;:—–-]+)([«»"“”„‟「」『』])$/, '$2')
}

// У цитаты уже могут быть кавычки — вторые не ставим.
// Пунктуацию сразу после открывающих и перед закрывающими кавычками убираем.
export function quoteAround(text) {
  let value = trimOuter(String(text || '').trim())
  if (!value) return ''
  const alreadyQuoted = QUOTE_MARKS.test(value)
  value = trimInside(value)
  if (!value) return ''
  return alreadyQuoted ? value : `«${value}»`
}

// «Текст цитаты» + строка источника, если он есть под цитатой.
export function formatQuote(text, source = null) {
  const quoted = quoteAround(text)
  if (!quoted) return ''
  if (!source?.name) return quoted
  return `${quoted}\n\n— ${source.name}${source.url ? `: ${source.url}` : ''}`
}

// Адрес выбранных стихов: книга с точкой, глава один раз, диапазоны через запятую.
// Например: Еф. 1:1,3 или Еф. 1:1-3,5.
export function formatVerseAddress(book, chapter, groups) {
  const name = String(book || '').replace(/\.$/, '')
  const ranges = groups
    .map((group) => (group.length === 1 ? String(group[0]) : `${group[0]}-${group[group.length - 1]}`))
    .join(',')
  return `${name}. ${chapter}:${ranges}`
}

// Между пропущенными стихами ставим <...>, как в выделении на сайте.
export function joinVerseGroups(groups) {
  return groups.map((group) => group.join(' ')).join(' <...> ')
}

// «Текст стиха» (Ин. 3:16) — адрес сразу после цитаты, без ссылки на сайт.
// Для нескольких стихов адрес собирается из диапазонов: (Мф. 15:1,3-5).
export function formatVerse(text, ref) {
  const quoted = quoteAround(text)
  if (!quoted) return ''
  return `${quoted} (${ref})`
}

// Источник под цитатой: параграф целиком в скобках — (О Крещении) или (Фрагменты, 33)
export function quoteSource(blockquote) {
  const next = blockquote?.nextElementSibling
  if (!next || next.tagName !== 'P') return null

  const raw = cleanText(next.textContent)
  if (!raw || raw.length > 240) return null
  if (!/^\(.+\)\.?$/.test(raw)) return null

  const name = raw.replace(/^\(\s*/, '').replace(/\s*\)\.?$/, '').trim()
  if (!name) return null

  const link = next.querySelector('a[href]')
  return { name, url: link ? absoluteHref(link.getAttribute('href')) : null }
}

// Ссылки в тексте сайта относительные; в приложении их origin — свой,
// поэтому источник ведёт на публичный адрес сайта, а не на WebView.
function absoluteHref(href) {
  const value = String(href || '')
  if (!value) return null
  try {
    return new URL(value, 'https://bibleox.com').href
  } catch {
    return null
  }
}

// Цитата из статьи: текст без кнопок/сносок + источник под ней.
export function quoteFromElement(blockquote) {
  const clone = blockquote.cloneNode(true)
  clone.querySelectorAll('sup.foot-ref, button').forEach((el) => el.remove())
  return {
    text: cleanText(nodeText(clone)),
    source: quoteSource(blockquote),
  }
}
