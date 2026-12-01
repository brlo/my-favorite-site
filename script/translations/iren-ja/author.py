#!/usr/bin/env python3
"""Авторская страница Иринея Лионского (ja): сборка body и YAML.

Источник структуры — RU-страница 457 (p457.html -> tmp/iren_ja/author/items.json:
h2/h3/p/quote/cite в порядке оригинала). Русская проза переведена паками
`tmp/iren_ja/author/out/p*.json`, цитаты взяты ДОСЛОВНО из ja-переводов трудов
и проверены `author_quotes_check.py` (файлы `out/q*.json`).

  python3 script/translations/iren-ja/author.py            # собрать body + YAML
  python3 script/translations/iren-ja/author.py --dry      # только проверки
"""
import glob
import html
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TMP = os.environ.get('IREN_JA_TMP', os.path.join(ROOT, 'tmp', 'iren_ja'))
AUTH = os.path.join(TMP, 'author')

VOL = {'b1': '第一巻', 'b2': '第二巻', 'b3': '第三巻', 'b4': '第四巻', 'b5': '第五巻'}
PATH = {'b1': 'Ir2B_異端反駁1', 'b2': 'Ir2C_異端反駁2', 'b3': 'Ir2D_異端反駁3',
        'b4': 'Ir2E_異端反駁4', 'b5': 'Ir2F_異端反駁5',
        'dem': 'Ir2G_使徒的宣教の証明'}
TITLE = {'dem': '使徒的宣教の証明'}
BASE = 'https://bibleox.com/ja/ja/w/'

# Цитаты не из «Против ересей»: текст дословно из ja-переводов (проверено),
# ссылка — на страницу труда.
SPECIAL = {
    0: dict(
        text=['これは、ポリュカルポスの弟子エイレナイオスの写本から、'
              'エイレナイオスと共に暮らしたことのあるガイオスが書き写したものです。'
              'そして私ソクラテスが、コリントでガイオスの写本から書き写しました。'],
        cite='ポリュカルポスの殉教', chap='22章',
        href=BASE + 'Pk1M_ポリュカルポスの殉教#HH-22'),
    22: dict(
        text=['キリスト——すべての被造物の中の初生の子——は、水と信仰によって、'
              'その方によって再生された新しい種族の始まりともなりました。'],
        cite='ユダヤ人トリュフォンとの対話', chap='84章',
        href=BASE + 'Ju2D_ユダヤ人トリュフォンとの対話#HH-84'),
    23: dict(
        text=['それから、私たちは彼らを水のある場所へ導きます。'
              '彼らは、私たち自身が新しく生まれたのと同じように新しく生まれます。'
              'すなわち、万物の父であり主である神と、私たちの救い主イエス・キリストと、'
              '聖霊の御名によって、そのとき水で洗われるのです。'
              'キリストが言われたからです。「新しく生まれなければ、'
              '天の御国に入ることはできません。」'],
        cite='弁明書 第一', chap='61章',
        href=BASE + 'Ju2C1_弁明書第一#HH-61--洗礼の施行について'),
}

# Цитаты, которых пока нет в ja: оговорка вместо цитаты.
SKIP = {
    12: '『断片』からの引用は、本サイトに日本語訳がないため省略します。',
    41: None,
}


REFERENCES = (
    '<p>翻訳原則：本ページは本サイトのロシア語版ページ'
    '（<a href="https://bibleox.com/ja/ru/w/Ириней_Лионский">エイレナイオス（リヨンの）</a>）からの翻訳です。'
    '引用はすべて本サイトの日本語訳（『異端反駁』第一〜第五巻、『ポリュカルポスの殉教』、'
    '『弁明書 第一』、『ユダヤ人トリュフォンとの対話』）から逐語的に取り、該当箇所へのリンクを付けました。'
    '強調（太字・着色）はロシア語版の標示に従っています。'
    '『断片』（断片33）からの引用は、本サイトに日本語訳がないため省略しました。'
    '『使徒的宣教の証明』からの引用も、同書の日本語訳（本サイト）から逐語的に取りました。'
    '『異端反駁』第一巻のラテン語原文（シモン・マゴスの項）は省略し、日本語訳と注を参照するようにしました。</p>'
    '<p>翻訳：ロジオン・ヴラソフ（AIツールを併用）。</p>'
)

def load_json(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def prose():
    out = {}
    for f in sorted(glob.glob(os.path.join(AUTH, 'out', 'p*.json'))):
        out.update(load_json(f))
    return out


def quotes():
    out = {}
    for f in sorted(glob.glob(os.path.join(AUTH, 'out', 'q*.json'))):
        out.update({int(k): v for k, v in load_json(f).items()})
    return out


def chapter_of(loc):
    m = re.fullmatch(r'(b\d|dem)/(\d+)/(\d+)', loc)
    if not m:
        return None
    return m.group(1), int(m.group(2)), int(m.group(3))


def cite_html(q, parts):
    """Подпись к цитате: книга/глава/стихи по фактическим частям.

    Стихи — это номера абзацев ja-перевода (в них проставлены «1. 2. …»),
    поэтому диапазон считается по частям, а не по одной первой.
    """
    if q in SPECIAL:
        s = SPECIAL[q]
        return f'<p>（<a href="{s["href"]}">『{s["cite"]}』{s.get("chap", "")}</a>）</p>'
    locs = []
    for p in parts:
        c = chapter_of(p.get('loc', ''))
        if c:
            locs.append(c)
    if not locs:
        return ''
    work = locs[0][0]
    chapters = [c[1] for c in locs]
    pars = [c[2] for c in locs]
    uniq = []
    for ch in chapters:
        if ch not in uniq:
            uniq.append(ch)
    head = f'『{TITLE[work]}』' if work == 'dem' else f'『異端反駁』{VOL[work]}'
    if work == 'dem':
        lo, hi = uniq[0], uniq[-1]
        head += f'{lo}節' if lo == hi else f'{lo}–{hi}節'
        href = f'{BASE}{PATH["dem"]}#HH-{lo}'
        return f'<p>（<a href="{href}">{head}</a>）</p>'
    if len(uniq) == 1:
        ch = uniq[0]
        ps = sorted(set(pars))
        if len(ps) == 1:
            sec = f'{ps[0] + 1}節'
        elif ps == list(range(ps[0], ps[-1] + 1)):
            sec = f'{ps[0] + 1}–{ps[-1] + 1}節'
        else:
            sec = '・'.join(str(x + 1) for x in ps) + '節'
        head += f'{ch}節' if work == 'dem' else f'{ch}章{sec}'
        anchor = '序' if ch == 0 else str(ch)
    elif uniq == list(range(uniq[0], uniq[-1] + 1)):
        head += f'{uniq[0]}–{uniq[-1]}節' if work == 'dem' else f'{uniq[0]}–{uniq[-1]}章'
        anchor = '序' if uniq[0] == 0 else str(uniq[0])
    else:
        bits = []
        for ch in uniq:
            first = pars[chapters.index(ch)]
            bits.append(f'{ch}節' if work == 'dem' else f'{ch}章{first + 1}節')
        head += '、'.join(bits)
        anchor = '序' if uniq[0] == 0 else str(uniq[0])
    href = f'{BASE}{PATH[work]}#HH-{anchor}'
    return f'<p>（<a href="{href}">{head}</a>）</p>'


NUM = re.compile(r'^\s*\d+\.\s*')

# В ja-абзаце на месте ссылок на Писание стояли маркеры {{B:…}}; при вычитке
# цитаты они оставили пустые скобки. Текст в JSON остаётся дословным, а на
# странице восстанавливаем сами ссылки.
EMPTY_PARENS = (
    ('いのちの飲み物を受け取ることができます</strong>（）',
     'いのちの飲み物を受け取ることができます</strong>'
     '（<a href="https://bibleox.com/ja/jp-ni/otkr/22/#L17">黙. 22:17</a>）'),
    ('盗人であり強盗です（）',
     '盗人であり強盗です'
     '（<a href="https://bibleox.com/ja/jp-ni/in/10/#L8-9">ヨハ. 10:8-9</a>）'),
)


def has_gap(prev, cur):
    """Есть ли пропуск между соседними частями цитаты (по loc абзацев)."""
    a = chapter_of(prev)
    b = chapter_of(cur)
    if not a or not b or a[0] != b[0]:
        return True
    if a[1] == b[1]:
        return b[2] > a[2] + 1
    if b[1] == a[1] + 1:
        return b[2] > 0
    return True


def blockquote(parts):
    # Склеиваем куски одного абзаца; между разными абзацами ставим <p>, а
    # «…» — только там, где в цитате действительно пропущен текст.
    chunks = []
    for p in parts:
        text = p.get('text', '').strip()
        if not text:
            continue
        for old, new in EMPTY_PARENS:
            text = text.replace(old, new)
        text = NUM.sub('', text)
        loc = p.get('loc', '')
        if chunks and chunks[-1][0] == loc:
            chunks[-1] = (loc, chunks[-1][1] + text)
        else:
            chunks.append((loc, text))
    if not chunks:
        return ''
    forces = {p.get('loc') for p in parts if p.get('gap_before')}
    out = []
    for i, (loc, text) in enumerate(chunks):
        if i and (has_gap(chunks[i - 1][0], loc) or loc in forces):
            out.append('<p>…</p>')
        out.append(f'<p>{text}</p>')
    return '<blockquote>' + ''.join(out) + '</blockquote>'


def main():
    dry = '--dry' in sys.argv
    items = load_json(os.path.join(AUTH, 'items.json'))
    pr = prose()
    qs = quotes()
    body = []
    missing = []
    for n, it in enumerate(items):
        t = it['type']
        if t in ('h2', 'h3', 'p'):
            bid = f'b{n:03d}'
            if bid not in pr:
                missing.append(bid)
                continue
            body.append(f'<{t}>{pr[bid]}</{t}>')
        elif t == 'quote':
            q = it['q']
            if q in SKIP:
                if SKIP[q]:
                    body.append(f'<p>（{SKIP[q]}）</p>')
                continue
            if q in SPECIAL:
                body.append(blockquote([{'text': x} for x in SPECIAL[q]['text']]))
                continue
            if q not in qs:
                missing.append(f'q{q}')
                continue
            body.append(blockquote(qs[q]['parts']))
        elif t == 'cite':
            q = it['q']
            if q in SKIP or q in SPECIAL:
                if q in SPECIAL:
                    body.append(cite_html(q, []))
                continue
            if q not in qs:
                continue
            body.append(cite_html(q, qs[q]['parts']))
    if missing:
        print('НЕТ ДАННЫХ:', ', '.join(missing))
        if dry:
            return 1
    text = ''.join(body)
    plain = re.sub(r'<[^>]+>', '', text)
    print(f'body: {len(text)} символов, блоков {len(body)}')
    print('цитат: ', text.count('<blockquote>'))
    print('кириллица в тексте:', len(re.findall(r'[А-Яа-яЁё]', plain)))
    print('латиница вне URL:', len(re.findall(r'[A-Za-z]', plain)))
    if text.count('<blockquote>') != 48:
        print('ВНИМАНИЕ: ожидалось 48 blockquote (43 из ересей + 3 внешних + 2 из «Доказательства»)')
    if dry:
        return 0
    yaml = [f'# Ириней Лионский: авторская страница (ja).',
            f'# Сборка: script/translations/iren-ja/author.py',
            'lang: ja',
            'list: chirch_writers_jp',
            'pages:',
            '  - src: Ириней_Лионский',
            '    path: Ir2A_リヨンのエイレナイオス2世紀',
            '    title: "エイレナイオス（リヨンの）、2世紀"',
            '    title_sub: "致命者（〜130-202）、リヨンの主教、初期キリスト教の神学者・弁証家・論争家、教父、スミルナの致命者ポリュカルポスの弟子"',
            '    meta_desc: "リヨンの致命者・主教エイレナイオス（〜130-202）、スミルナのポリュカルポスの弟子——その生涯と、神と三位一体、キリストと受肉、教会と聖伝、機密と終末についての教えを、本人の言葉で。"',
            '    menu: { parent: "2世紀", title: "エイレナイオス（リヨンの）、致命者（〜130-202）", priority: 5, replace: "リヨンのイレナエウス、殉教者（～130-202）" }',
            '    copy_cover: true',
            '    update: true',
            '    body: |-',
            '      ' + text,
            '    references: |-',
            '      ' + REFERENCES]
    out = os.path.join(ROOT, 'db', 'translations', 'ja', 'ir_00_author.yml')
    with open(out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(yaml) + '\n')
    print('YAML:', out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
