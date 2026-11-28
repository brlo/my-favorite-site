import { test } from 'node:test'
import assert from 'node:assert/strict'
import { jpBoxCalque, jpBoxRubyfy, jpBoxNotes, jpBoxVerse, jpBoxPlain, jpBoxBookName, ORTHODOX_NAMES } from '../src/lib/jpbox.js'

test('jp-box: калька оставляет общепринятый вариант', () => {
  assert.equal(jpBoxCalque('{恵[めぐ]み|恩寵[おんちょう]}'), '恵[めぐ]み')
  assert.equal(jpBoxCalque('{聖霊[せいれい]|聖神[せいしん]}によって'), '聖霊[せいれい]によって')
  // полная японская вертикальная черта тоже считается разделителем
  assert.equal(jpBoxCalque('{A｜B}'), 'A')
  assert.equal(jpBoxCalque('〔主[しゅ]である〕'), '〔主[しゅ]である〕')
})

test('jp-box: фуригана, включая 々', () => {
  assert.equal(jpBoxRubyfy('主[しゅ]'), '<ruby><rb>主</rb><rt>しゅ</rt></ruby>')
  assert.equal(jpBoxRubyfy('人々[ひとびと]'), '<ruby><rb>人々</rb><rt>ひとびと</rt></ruby>')
  assert.equal(jpBoxRubyfy('恵[めぐ]み'), '<ruby><rb>恵</rb><rt>めぐ</rt></ruby>み')
  // слова Христа и Богородицы не ломаются
  assert.equal(jpBoxRubyfy('<j>見[み]よ</j>'), '<j><ruby><rb>見</rb><rt>み</rt></ruby>よ</j>')
})

test('jp-box: сноска-звёздочка и экранирование текста пояснения', () => {
  const html = jpBoxNotes('内[うち]{{1}}にある', { 1: 'a "b" <c>' })
  assert.match(html, /<span class="bib-note"[^>]*data-tip="a &quot;b&quot; &lt;c&gt;"[^>]*>＊<\/span>/)
  assert.ok(html.endsWith('にある'))
})

test('jp-box: без пояснения маркер убирается, а не показывается сырым', () => {
  assert.equal(jpBoxNotes('内[うち]{{1}}', null), '内[うち]')
  assert.equal(jpBoxNotes('内[うち]{{2}}にある', { 1: 'x' }), '内[うち]にある')
})

test('jp-box: полный рендер стиха', () => {
  const html = jpBoxVerse('<j>神[かみ]の国[くに]はあなたがたの内[うち]{{1}}にある</j>', { 1: 'пояснение' })
  assert.equal(
    html,
    '<j><ruby><rb>神</rb><rt>かみ</rt></ruby>の<ruby><rb>国</rb><rt>くに</rt></ruby>はあなたがたの' +
      '<ruby><rb>内</rb><rt>うち</rt></ruby><span class="bib-note" tabindex="0" role="note" data-tip="пояснение">＊</span>にある</j>'
  )
})

test('jp-box: калька 「正教」 берёт традиционный вариант', () => {
  assert.equal(jpBoxCalque('{恵[めぐ]み|恩寵[おんちょう]}', true), '恩寵[おんちょう]')
  assert.equal(
    jpBoxVerse('{聖霊[せいれい]|聖神[せいしん]}', null, { orthodox: true }),
    '<ruby><rb>聖神</rb><rt>せいしん</rt></ruby>'
  )
})

test('jp-box: традиционные имена и оговорки', () => {
  assert.equal(jpBoxVerse('イエス・キリスト', null, { orthodox: true }), 'イイスス・ハリストス')
  assert.equal(jpBoxVerse('聖霊[せいれい]', null, { orthodox: true }), '<ruby><rb>聖神</rb><rt>せいしん</rt></ruby>')
  assert.equal(jpBoxVerse('反キリスト', null, { orthodox: true }), '反キリスト')
  assert.equal(jpBoxVerse('ユダヤとユダ', null, { orthodox: true }), 'ユダヤとイウダ')
  assert.equal(jpBoxVerse('ヨナタンとヨナ', null, { orthodox: true }), 'ヨナタンとイオナ')
  assert.equal(jpBoxVerse('アポロニアとアポロ', null, { orthodox: true }), 'アポロニアとアポロス')
  // в обычном режиме имена не меняются
  assert.equal(jpBoxVerse('イエス・キリスト'), 'イエス・キリスト')
})

test('jp-box: карта имён скопирована из веб-хелпера целиком', () => {
  // сторожевые имена из начала и конца JP_BOX_ORTHODOX_NAMES
  assert.equal(ORTHODOX_NAMES['聖霊[せいれい]'], '聖神[せいしん]')
  assert.equal(ORTHODOX_NAMES['イエス'], 'イイスス')
  assert.equal(ORTHODOX_NAMES['シラス'], 'シラ')
  assert.equal(Object.keys(ORTHODOX_NAMES).length, 56)
})

test('jp-box: церковные названия книг в режиме 「正教」', () => {
  const lk = { code: 'lk', name: 'От Луки', short: 'Лк', jp_box_name: 'ルカ福音', jp_box_short: 'ルカ' }
  assert.equal(jpBoxBookName(lk), 'От Луки')
  assert.equal(jpBoxBookName(lk, false, true), 'Лк')
  assert.equal(jpBoxBookName(lk, true), 'ルカ福音')
  assert.equal(jpBoxBookName(lk, true, true), 'ルカ')
  // в старом манифесте церковных названий ещё нет — откатываемся на обычные
  assert.equal(jpBoxBookName({ code: 'lk', name: 'От Луки', short: 'Лк' }, true), 'От Луки')
  assert.equal(jpBoxBookName(null, true), '')
})

test('jp-box: текст для поисковой выдачи без маркеров', () => {
  assert.equal(jpBoxPlain('{恵[めぐ]み|恩寵[おんちょう]}の内[うち]{{1}}'), '恵[めぐ]みの内[うち]')
  assert.equal(jpBoxPlain('{恵[めぐ]み|恩寵[おんちょう]}をイエスに{{1}}', true), '恩寵[おんちょう]をイイススに')
})
