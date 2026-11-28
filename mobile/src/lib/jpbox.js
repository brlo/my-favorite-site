// Разметка перевода jp-box (ビブレオックス訳) — как её раскрывает сайт.
// Калька {A|B} → A (или B в режиме 「正教」), фуригана 漢字[かな] → <ruby>,
// сноски {{n}} → ＊ с подсказкой. Модуль без зависимостей от DOM, чтобы
// тестировать в node.

const CALQUE = /\{([^{}|｜]*)[|｜]([^{}|｜]*)\}/g
// Границы те же, что у веб-конвертера (convertToRuby): 々 входит в «иероглифы».
const FURIGANA = /([\u4e00-\u9fff\u3400-\u4dbf\u3005]+)\[([\u3040-\u309f\u30a0-\u30ff]+)\]/g
const NOTE = /\{\{(\d+)\}\}/g

// Имена и термины для режима 「正教」 — копия ApplicationHelper::JP_BOX_ORTHODOX_NAMES.
// Порядок важен: замены идут по очереди, как gsub в веб-хелпере.
export const ORTHODOX_NAMES = {
  '聖霊[せいれい]': '聖神[せいしん]',
  '聖霊': '聖神',
  'イエス': 'イイスス',
  'ダビデ': 'ダワィド',
  'モーセ': 'モイセイ',
  'ヨハネ': 'イオアン',
  'ペトロ': 'ペトル',
  'ヤコブ': 'イアコフ',
  'アンデレ': 'アンドレイ',
  'ヘロデ': 'イロド',
  'マリア': 'マリヤ',
  'サタン': 'サタナ',
  'パウロ': 'パワェル',
  'テモテ': 'ティモフェイ',
  'ヨセフ': 'イオシフ',
  'インマヌエル': 'エムマヌイル',
  'テトス': 'ティト',
  'ピレモン': 'フィリモン',
  'ステファノ': 'ステファン',
  'ピリポ': 'フィリップ',
  'サウロ': 'サウル',
  'バルナバ': 'ワルナワ',
  'アブラハム': 'アウラアム',
  'アブラム': 'アウラム',
  'ファラオ': 'ファラオン',
  'ハガル': 'アガリ',
  'セム': 'シム',
  'イサク': 'イサアク',
  'アロン': 'アアロン',
  'エリヤ': 'イリヤ',
  'イザヤ': 'イサイヤ',
  'エレミヤ': 'イエレミヤ',
  'ダニエル': 'ダニイル',
  'ヨブ': 'イオフ',
  'ノア': 'ノイ',
  'エノク': 'エノフ',
  'アベル': 'アワェリ',
  'ラハブ': 'ラアフ',
  'サムエル': 'サムイル',
  'サムソン': 'サムプソン',
  'メルキセデク': 'メルヒセデク',
  'ザカリヤ': 'ザハリヤ',
  'エリサベト': 'エリサワェタ',
  'トマス': 'フォマ',
  'マルタ': 'マルファ',
  'ラザロ': 'ラザリ',
  'アサフ': 'イサフ',
  'ニコデモ': 'ニコディム',
  'マタイ': 'マトフェイ',
  'バルトロマイ': 'ワルフォロメイ',
  'ゼベダイ': 'ゼワェデイ',
  'アルファイ': 'アルフェイ',
  'アナニア': 'アナニヤ',
  'コラ': 'コレイ',
  'レビ': 'レワィ',
  'シラス': 'シラ',
}

// {A|B} → A, в режиме 「正教」 — B
export function jpBoxCalque(text, orthodox = false) {
  return String(text ?? '').replace(CALQUE, orthodox ? '$2' : '$1')
}

// Традиционные имена поверх кальки — те же правила и в том же порядке,
// что в ApplicationHelper#jp_box_text. Оговорки (アポロニア, ヨナタン,
// 反キリスト, ユダヤ) не трогаем.
export function jpBoxOrthodoxNames(text) {
  let s = String(text ?? '')
  for (const [from, to] of Object.entries(ORTHODOX_NAMES)) s = s.split(from).join(to)
  s = s.replace(/アポロ(?!ニア)/g, 'アポロス')
  s = s.replace(/ヨナ(?!タン)/g, 'イオナ')
  // lookbehind нет в старых WebView — проверяем предыдущий символ сами
  s = s.replace(/キリスト/g, (m, offset) => (s[offset - 1] === '反' ? m : 'ハリストス'))
  s = s.replace(/ユダ(?!ヤ)/g, 'イウダ')
  return s
}

// 漢字[かな] → <ruby><rb>漢字</rb><rt>かな</rt></ruby>
export function jpBoxRubyfy(html) {
  return String(html ?? '').replace(FURIGANA, '<ruby><rb>$1</rb><rt>$2</rt></ruby>')
}

function escapeAttr(s) {
  return s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c])
}

// {{n}} → звёздочка со сноской из notes[n]. Если пояснения нет (пакет скачан
// до появления сносок), маркер убираем: сырое {{n}} хуже, чем пробел.
export function jpBoxNotes(html, notes = null) {
  return String(html ?? '').replace(NOTE, (m, n) => {
    const tip = notes?.[n]
    if (!tip) return ''
    return `<span class="bib-note" tabindex="0" role="note" data-tip="${escapeAttr(String(tip))}">＊</span>`
  })
}

// Полный рендер стиха jp-box
export function jpBoxVerse(text, notes = null, { orthodox = false } = {}) {
  const s = jpBoxCalque(text, orthodox)
  return jpBoxNotes(jpBoxRubyfy(orthodox ? jpBoxOrthodoxNames(s) : s), notes)
}

// Название книги Библии для показа. В режиме 「正教」 у jp-box — церковная
// форма, как bib_book_name на сайте; иначе обычное название из манифеста.
export function jpBoxBookName(book, orthodox = false, short = false) {
  if (!book) return ''
  const key = short ? 'short' : 'name'
  const name = orthodox ? book[short ? 'jp_box_short' : 'jp_box_name'] : null
  return name || book[key] || book.code || ''
}

// Текст без разметки — для поисковой выдачи (фуригану снимает stripTags)
export function jpBoxPlain(text, orthodox = false) {
  const s = jpBoxCalque(text, orthodox)
  return (orthodox ? jpBoxOrthodoxNames(s) : s).replace(NOTE, '')
}
