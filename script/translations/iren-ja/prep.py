#!/usr/bin/env python3
"""Ириней Лионский, «Против ересей»: пакеты для перевода на японский.

Источники (выгрузки страниц сайта в tmp/iren_ja/src/p<id>.html):
  ru  — перевод Preobrazhensky 1871 (эталон структуры: главы и абзацы);
  en  — ANF (контроль, нумерация разделов);
  la  — Harvey 1857 (основной свидетель книг 1–5);
  grc — греческий текст, где сохранился (Harvey).
Структура японской страницы — 1:1 с RU: тот же h2 (номер главы) и те же абзацы
(номера «1. 2. …» сохраняются). Латынь и греческий даются целой главой: переводчик
сам находит соответствующее место, RU/EN — контроль.

  python3 script/translations/iren-ja/prep.py b1 0 1 2 3
"""
import html
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TMP = os.environ.get('IREN_JA_TMP', os.path.join(ROOT, 'tmp', 'iren_ja'))
SRC = os.path.join(TMP, 'src')

WORKS = {
    'b1': dict(ru=458, en=543, la=1511, grc=946, title='異端反駁 第一巻'),
    'b2': dict(ru=460, en=544, la=2563, grc=945, title='異端反駁 第二巻'),
    'b3': dict(ru=461, en=545, la=2564, grc=947, title='異端反駁 第三巻'),
    'b4': dict(ru=462, en=546, la=2565, grc=948, title='異端反駁 第四巻'),
    'b5': dict(ru=463, en=547, la=2566, grc=949, title='異端反駁 第五巻'),
    # RU 459 разбито на <h3> (1–100), EN 542 — абзацы с номерами разделов.
    'dem': dict(ru=459, en=542, la=None, grc=None, title='使徒的宣教の証明',
                heading='h3', en_numbered=True),
    # 'frag' — «Фрагменты» не переводим (решение пользователя 30.11.2026).
}

GLOSSARY = """\
- エイレナイオス（リヨンの）; ポリュカルポス（スミルナの）
- 異端反駁（Adversus haereses / Πρὸς αἱρέσεις）、使徒的宣教の証明、断片
- Πλήρωμα プレーローマ、αἰών アイオーン、Βυθός ビュトス、Σιγή シゲー、
  Ἔννοια エンノイア、Νοῦς ヌース、Ἀλήθεια アレーテイア、Λόγος ロゴス、
  Ζωή ゾーエー、Ἄνθρωπος アントローポス、Ἐκκλησία エクレーシア、
  Παράκλητος パラクレートス、Σοφία ソフィア、Δημιουργός デーミウルゴス、
  Ὀγδοάς オグドアス、Δεκάς デカス、Δωδεκάς ドデカス、Προαρχή プロアルケー、
  Προπάτωρ プロパトール、Ἀχαμώθ アカモート、Βαρβηλώ バルベーロー
- ウァレンティノス、プトレマイオス、マルコス、バシレイデス、サトゥルニノス、
  ケリントス、カルポクラテス、シモン（魔術師）、メナンドロス、ケルドン、マルキオン
- カイン派、オフィス派、セト派、ニコライ派、エビオン派
- 異端、異端者、グノーシス、救い主、主教、司祭、輔祭、聖伝、機密、洗礼、
  復活、永遠の命、聖書、旧約聖書、新約聖書
"""


def read_page(pid):
    with open(os.path.join(SRC, f'p{pid}.html'), encoding='utf-8') as f:
        return f.read()


def plain(fragment):
    text = re.sub(r'<br\s*/?>', '\n', fragment)
    text = re.sub(r'</p\s*>', '\n', text)
    text = re.sub(r'<[^>]+>', '', text)
    text = html.unescape(text)
    text = text.replace('\xa0', ' ')
    return '\n'.join(line.strip() for line in text.split('\n') if line.strip())


def parse_simple(body, heading='h2'):
    """RU/EN: h2 + <p>; заголовок 'Предисловие'/'Preface' -> глава 0.

    «Доказательство» (RU 459) разбито на h3, поэтому тег заголовка параметризован.
    """
    tag = re.escape(heading)
    parts = re.split(rf'<{tag}[^>]*>(.*?)</{tag}>', body, flags=re.S)
    chapters = []
    for i in range(1, len(parts), 2):
        title = plain(parts[i]).strip()
        paras = [plain(p) for p in re.findall(r'<p[^>]*>(.*?)</p>', parts[i + 1], flags=re.S)]
        paras = [p for p in paras if p]
        num = 0 if re.match(r'(Предисловие|Preface|Προοίμιον)', title, re.I) else int(re.match(r'\d+', title).group())
        chapters.append(dict(title=title, num=num, paras=paras))
    return chapters


def parse_numbered(body, total=100):
    """EN «Доказательства» (542): абзацы без заголовков, разделы «1. 2. …».

    Секции нумерованы в начале абзаца, но иногда два раздела слиты в один <p>,
    поэтому границы ищем последовательным счётом номеров 1..total.
    """
    text = '\n'.join(plain(p) for p in re.findall(r'<p[^>]*>(.*?)</p>', body, flags=re.S))
    marks = list(re.finditer(r'(?m)(?:^|\s)(\d{1,3})\.\s+', text))
    bounds = []
    expected = 1
    for m in marks:
        if int(m.group(1)) == expected:
            bounds.append(m)
            expected += 1
    if expected != total + 1:
        raise ValueError(f'EN: найдено {expected - 1} разделов вместо {total}')
    chapters = []
    for k, m in enumerate(bounds):
        start = m.start(1)
        end = bounds[k + 1].start(1) if k + 1 < len(bounds) else len(text)
        chunk = text[start:end].strip()
        title = str(k + 1)
        chapters.append(dict(title=title, num=k + 1, paras=[chunk]))
    return chapters


def parse_witness(body):
    """LA/GRC: h2 вида '10 (2)' / '… (3)'; блоки '…' наследуют номер главы.

    Возвращает {num: [text, ...]}. Для главы 0 (предисловие) ключ 0.
    """
    parts = re.split(r'<h2[^>]*>(.*?)</h2>', body, flags=re.S)
    out = {}
    current = None
    for i in range(1, len(parts), 2):
        title = plain(parts[i]).strip()
        if re.match(r'(Предисловие|Preface|Προοίμιον|PRÆ|PRAE|PREF)', title, re.I):
            current = 0
        else:
            m = re.match(r'(\d+)', title)
            if m:
                current = int(m.group(1))
            elif title.startswith('…') and current is not None:
                pass
            else:
                continue
        out.setdefault(current, []).extend(plain(p) for p in re.findall(
            r'<p[^>]*>(.*?)</p>', parts[i + 1], flags=re.S) if plain(p))
    return out


def section_label(text):
    """'1.2.1 ...' / '1.28.3 ...' — греческая/латинская нумерация из издания."""
    m = re.match(r'(1\.\d+\.\d+)\s+', text)
    return m.group(1) if m else None


def make_pack(work, ch, ru, en, la, grc):
    w = WORKS[work]
    ru_ch = next(c for c in ru if c['num'] == ch)
    en_ch = next((c for c in en if c['num'] == ch), None)
    lines = []
    lines.append(f"# {w['title']} — глава {ch if ch else '序'}")
    lines.append('')
    lines.append('## Задание')
    lines.append('')
    lines.append('Переведи главу на японский язык. Структура — **1:1 с русским блоком**:')
    lines.append(f"в нём {len(ru_ch['paras'])} абзацев; верни ровно столько же, в том же порядке")
    lines.append('и с теми же номерами «1. 2. …» (абзац без номера — продолжение предыдущего).')
    if work == 'dem':
        lines.append('Текст — по русскому переводу (армянский оригинал на сайте отсутствует),')
        lines.append('английский (ANF) — контроль, не подстрочник. Где английский расходится')
        lines.append('с русским, следуй более полному чтению и отметь это в `notes` (не в тексте).')
        lines.append('Маркеры вида «[1]» в EN — сноски издания ANF; в японский текст их не переносить.')
    else:
        lines.append('Текст — с греческого, где он сохранился; где греческий утрачен —')
        lines.append('с латыни (основной свидетель для этих мест). Русский и английский —')
        lines.append('контроль, не подстрочник. Если оригинал')
        lines.append('расходится с русским, следуй оригиналу и отметь это в `notes` (не в тексте).')
    lines.append('Не добавляй от себя заголовков, вступлений и пояснений в текст.')
    lines.append('')
    lines.append('Ссылки на Писание: после цитаты ставь `{{B:mf 11:27}}` (книга — код')
    lines.append('из ja.yml, номер — по 新共同訳/jp-ni; диапазон `11:27-30`, несколько мест')
    lines.append('через `;`). Если Ириней цитирует по LXX и номер псалма другой — ставь')
    lines.append('номер jp-ni, а LXX-номер объясни в сноске `{{N:...}}`.')
    lines.append('')
    lines.append('Сноски: `{{N:key}}` в тексте и объект `notes` в JSON; сборщик')
    lines.append('пронумерует их по порядку. Греческие термины — по-гречески.')
    lines.append('')
    lines.append('## Глоссарий')
    lines.append('')
    lines.append('Полный глоссарий (имена, гностические термины, стиль):')
    lines.append('`script/translations/iren-ja/glossary.md`. Кратко:')
    lines.append('')
    lines.append(GLOSSARY)
    lines.append('')
    lines.append('## RU — эталон структуры')
    lines.append('')
    for i, p in enumerate(ru_ch['paras'], 1):
        lines.append(f'**[{i}]** {p}')
        lines.append('')
    if en_ch:
        lines.append('## EN — контроль (ANF)')
        lines.append('')
        for i, p in enumerate(en_ch['paras'], 1):
            lines.append(f'**[{i}]** {p}')
            lines.append('')
    la_text = la.get(ch, [])
    lines.append('## LATIN — основной свидетель (Harvey 1857)')
    lines.append('')
    if la_text:
        for block in la_text:
            label = section_label(block)
            if label:
                lines.append(f'*({label})*')
            lines.append(block)
            lines.append('')
    else:
        lines.append('*(латинского текста этой главы нет в выгрузке)*')
        lines.append('')
    grc_text = grc.get(ch, [])
    lines.append('## GREEK — где сохранился')
    lines.append('')
    if grc_text:
        for block in grc_text:
            label = section_label(block)
            if label:
                lines.append(f'*({label})*')
            lines.append(block)
            lines.append('')
    elif work == 'dem':
        lines.append('*(греческого текста нет: «Доказательство» сохранилось '
                     'только в армянском переводе)*')
        lines.append('')
    else:
        lines.append('*(греческий текст этой главы утрачен — переводи с латыни)*')
        lines.append('')
    lines.append('## Формат ответа')
    lines.append('')
    lines.append('JSON без markdown-обёртки:')
    lines.append('')
    lines.append('```json')
    lines.append('{')
    lines.append(f'  "work": "{work}", "chapter": {ch},')
    lines.append('  "paras": ["1. …", "…", "2. …"],')
    lines.append('  "notes": {"key": "текст сноски"}')
    lines.append('}')
    lines.append('```')
    lines.append('')
    lines.append(f'Файл: `{TMP}/out/{work}/{ch:02d}.json`.')
    return '\n'.join(lines) + '\n'


def main():
    if len(sys.argv) < 2:
        sys.exit('usage: prep.py <work> [chapters...]')
    work = sys.argv[1]
    w = WORKS[work]
    ru = parse_simple(read_page(w['ru']), w.get('heading', 'h2'))
    en_body = read_page(w['en'])
    en = parse_numbered(en_body) if w.get('en_numbered') else parse_simple(en_body)
    la = parse_witness(read_page(w['la'])) if w.get('la') else {}
    grc = parse_witness(read_page(w['grc'])) if w.get('grc') else {}
    chapters = [int(x) for x in sys.argv[2:]] or [c['num'] for c in ru]
    outdir = os.path.join(TMP, 'packs', work)
    os.makedirs(outdir, exist_ok=True)
    for ch in chapters:
        text = make_pack(work, ch, ru, en, la, grc)
        with open(os.path.join(outdir, f'{ch:02d}.md'), 'w', encoding='utf-8') as f:
            f.write(text)
        print(f'{work}/{ch:02d}.md — {len(text)} символов')


if __name__ == '__main__':
    main()
