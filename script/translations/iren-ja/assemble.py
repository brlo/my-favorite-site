#!/usr/bin/env python3
"""Сборка японского перевода «Против ересей» Иринея из JSON-глав.

Проверки: число абзацев = RU-эталону, кириллицы нет, ссылки на стихи
существуют в jp-ni, сноски идут по порядку. Пишет YAML для
pages:import_translations, когда готовы все главы труда.

  python3 script/translations/iren-ja/assemble.py b1          # собрать всё
  python3 script/translations/iren-ja/assemble.py b1 0 1      # только пилот
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TMP = os.environ.get('IREN_JA_TMP', os.path.join(ROOT, 'tmp', 'iren_ja'))
sys.path.insert(0, HERE)

from prep import WORKS, parse_simple, read_page  # noqa: E402

BPL = re.compile(r'\{\{B:([^}]+)\}\}')
BBL = re.compile(r'\{\{BB:([^}]+)\}\}')
NPL = re.compile(r'\{\{N:([\w.-]+)\}\}')
CYR = re.compile(r'[А-Яа-яЁё]')

REFS = {
    'b1': ('Ириней_Лионский-Против_ересей', 'LATIN-Adversus_haereses_LIBER_I',
           'Az9E_Ἔλεγχος_καὶ_ἀνατροπὴ_τῆς_ψευδωνύμου_γνώσεως_Κατὰ_αἱρέσεων__Βιβλίον_1',
           'Adversus haereses, Liber I', 'Harvey 1857'),
    'b2': ('Ириней_Лионский-Против_Ересей-2', 'LATIN-Adversus_haereses_LIBER_II',
           'b9vD_Ἔλεγχος_καὶ_ἀνατροπὴ_τῆς_ψευδωνύμου_γνώσεως_Κατὰ_αἱρέσεων__Βιβλίον_2',
           'Adversus haereses, Liber 2', 'Harvey 1857'),
    'b3': ('Ириней_Лионский-Против_ересей-3', 'LATIN-Adversus_haereses,_LIBER_III',
           'jzHD_Ἔλεγχος_καὶ_ἀνατροπὴ_τῆς_ψευδωνύμου_γνώσεως_Κατὰ_αἱρέσεων__Βιβλίον_3',
           'Adversus haereses, Liber 3', 'Harvey 1857'),
    'b4': ('Ириней_Лионский-Против_ересей-4', 'LATIN-Adversus_haereses,_LIBER_IV',
           'NRko_Ἔλεγχος_καὶ_ἀνατροπὴ_τῆς_ψευδωνύμου_γνώσεως_Κατὰ_αἱρέσεων__Βιβλίον_4',
           'Adversus haereses, Liber 4', 'Harvey 1857'),
    'b5': ('Ириней_Лионский-Против_ересей-5', 'LATIN-Adversus_haereses,_LIBER_V',
           '8q46_Ἔλεγχος_καὶ_ἀνατροπὴ_τῆς_ψευδωνύμου_γνώσεως_Κατὰ_αἱρέσεων__Βιβλίον_5',
           'Adversus haereses, Liber 5', 'Harvey 1857'),
    'dem': ('Ириней_Лионский-Доказательство_апостольской_проповеди',
            'YQKGC4v5_The_Proof_Demonstration_of_the_Apostolic_Preaching',
            None, 'The Proof (Demonstration) of the Apostolic Preaching', None),
}

META = {
    'b1': dict(path='Ir2B_異端反駁1', title='異端反駁 第一巻',
               title_sub='偽りの名の知識の反駁と論破',
               meta_desc='リヨンのエイレナイオスがグノーシス主義の諸学派を論駁した『異端反駁』第一巻。ラテン語本文と保存されているギリシア語本文からの翻訳。',
               parent='論争', priority=1, menu_title='異端反駁 1'),
    'b2': dict(path='Ir2C_異端反駁2', title='異端反駁 第二巻',
               title_sub='偽りの名の知識の反駁と論破',
               meta_desc='『異端反駁』第二巻。グノーシス主義の教説を、唯一の造り主なる神と被造世界の善さに基づいて論駁する。ラテン語本文からの翻訳。',
               parent='論争/異端反駁', priority=2, menu_title='異端反駁 2'),
    'b3': dict(path='Ir2D_異端反駁3', title='異端反駁 第三巻',
               title_sub='偽りの名の知識の反駁と論破',
               meta_desc='『異端反駁』第三巻。使徒たちの聖伝と教会の連続する主教職に基づき、キリストの受肉と唯一の教会を証しする。ラテン語本文と保存されているギリシア語本文からの翻訳。',
               parent='論争/異端反駁', priority=3, menu_title='異端反駁 3'),
    'b4': dict(path='Ir2E_異端反駁4', title='異端反駁 第四巻',
               title_sub='偽りの名の知識の反駁と論破',
               meta_desc='『異端反駁』第四巻。旧約の神と福音の神は同一であることを、主の言葉と預言者たちの証しによって示す。ラテン語本文からの翻訳。',
               parent='論争/異端反駁', priority=4, menu_title='異端反駁 4'),
    'b5': dict(path='Ir2F_異端反駁5', title='異端反駁 第五巻',
               title_sub='偽りの名の知識の反駁と論破',
               meta_desc='『異端反駁』第五巻。復活、肉体、終末、反キリストについて語り、神の救いの計画の完成を示す。ラテン語本文と保存されているギリシア語本文からの翻訳。',
               parent='論争/異端反駁', priority=5, menu_title='異端反駁 5'),
    'dem': dict(path='Ir2G_使徒的宣教の証明', title='使徒的宣教の証明',
                title_sub=None,
                meta_desc='リヨンのエイレナイオスが、キリスト教の信仰を旧約の預言と使徒たちの宣教に基づいて簡潔に示した『使徒的宣教の証明』。',
                parent='カテキズム', priority=1),
}


def ja_book_abbr():
    """Коды книг и сокращения из config/locales/ja.yml (блок books.short)."""
    text = open(os.path.join(ROOT, 'config', 'locales', 'ja.yml'), encoding='utf-8').read()
    block = text.split('    short:', 1)[1].split('\n    mid:', 1)[0]
    abbr = {}
    for line in block.splitlines():
        m = re.match(r'\s{6}([a-z0-9]+):\s*(\S+)', line)
        if m:
            abbr[m.group(1)] = m.group(2)
    return abbr


ABBR = ja_book_abbr()


def psql(sql):
    out = subprocess.run(
        ['docker', 'exec', 'bibpostgres', 'psql', '-U', 'bibleox', 'bibleox_development', '-t', '-A', '-c', sql],
        capture_output=True, text=True)
    if out.returncode:
        raise RuntimeError(out.stderr)
    return out.stdout


def resolve_refs(text, missing):
    """{{B:...}} -> jp-ni, {{BB:...}} -> jp-box; проверяет стихи в базе."""
    def one(spec, tr):
        mm = re.fullmatch(r'([a-z0-9]+)\s+(\d+):(\d+)(?:-(\d+))?', spec.strip())
        if not mm:
            raise ValueError(f'плохая библейская ссылка: {spec!r}')
        book, ch, vs1, vs2 = mm.group(1), int(mm.group(2)), int(mm.group(3)), mm.group(4)
        if book not in ABBR:
            raise ValueError(f'неизвестный код книги: {book}')
        vs2 = int(vs2) if vs2 else vs1
        label = f'{ABBR[book]}. {ch}:{vs1}' + (f'-{vs2}' if vs2 != vs1 else '')
        href = f'https://bibleox.com/ja/{tr}/{book}/{ch}/#L{vs1}' + (f'-{vs2}' if vs2 != vs1 else '')
        return (tr, book, ch, vs1, vs2, label, href)

    refs = []
    for rx, tr in ((BPL, 'jp-ni'), (BBL, 'jp-box')):
        for m in rx.finditer(text):
            refs.extend(one(spec, tr) for spec in m.group(1).split(';'))

    for tr in ('jp-ni', 'jp-box'):
        addrs = sorted({f'{b}:{c}:{v}' for t, b, c, v1, v2, *_ in refs if t == tr
                        for v in range(v1, v2 + 1)})
        if not addrs:
            continue
        found = set(psql(f"SELECT address FROM verses WHERE tr_code='{tr}' AND address IN (" +
                         ','.join("'" + a + "'" for a in addrs) + ')').split())
        for a in addrs:
            if a not in found:
                missing.append(a)

    def links(m, tr):
        return '、'.join(f'<a href="{href}">{label}</a>'
                         for _, _, _, _, _, label, href in
                         (one(spec, tr) for spec in m.group(1).split(';')))

    text = BPL.sub(lambda m: links(m, 'jp-ni'), text)
    return BBL.sub(lambda m: links(m, 'jp-box'), text)

def build_chapter(work, ch, ru, missing_verses, missing_notes, offset=0):
    path = os.path.join(TMP, 'out', work, f'{ch:02d}.json')
    data = json.load(open(path, encoding='utf-8'))
    ru_ch = next(c for c in ru if c['num'] == ch)
    if len(data['paras']) != len(ru_ch['paras']):
        raise ValueError(f'{work}/{ch}: абзацев {len(data["paras"])}, в RU {len(ru_ch["paras"])}')
    notes = data.get('notes') or {}
    order = []

    def note(m):
        key = m.group(1)
        if key not in notes:
            missing_notes.append((ch, key))
            return m.group(0)
        if key not in order:
            order.append(key)
        return f'[{order.index(key) + 1 + offset}]'

    paras = []
    for p in data['paras']:
        p = NPL.sub(note, p)
        p = resolve_refs(p, missing_verses)
        if CYR.search(p):
            raise ValueError(f'{work}/{ch}: кириллица в абзаце: {CYR.search(p).group()}')
        paras.append(f'<p>{p}</p>')
    h2 = '序' if ch == 0 else str(ch)
    body = f'<h2>{h2}</h2>' + ''.join(paras)
    refs = ''
    if order:
        refs += '<ol>' + ''.join(f'<li><p>{notes[k]}</p></li>' for k in order) + '</ol>'
    return body, refs


def source_line(work):
    ru_path, la_path, grc_path, la_title, edition = REFS[work]
    parts = ['翻訳：ロジオン・ヴラソフ（AIツールを併用）。']
    if la_path:
        parts.append(f'底本：ラテン語本文『{la_title}』（{edition}、'
                     f'<a href="https://bibleox.com/ja/la/w/{la_path}">本サイトのラテン語版</a>）')
        if grc_path:
            parts.append('および保存されている箇所のギリシア語本文'
                         f'（<a href="https://bibleox.com/ja/grc/w/{grc_path}">本サイトのギリシア語版</a>）')
        parts.append('。')
    else:
        parts.append(f'底本：ロシア語版（<a href="https://bibleox.com/ja/ru/w/{ru_path}">本サイト</a>）'
                     'および英語版（ANF）。')
    parts.append(f'参照：ロシア語訳（<a href="https://bibleox.com/ja/ru/w/{ru_path}">本サイトのロシア語版</a>、'
                 'プレオブラジェンスキー、1871年）、英訳（ANF）。')
    parts.append('聖書の引用はエイレナイオス自身の語句に従って訳し、新共同訳と異なる箇所は注で説明します。')
    return ''.join(parts)


def build_work(work, chapters=None, is_partial=False):
    w = WORKS[work]
    ru = parse_simple(read_page(w['ru']), w.get('heading', 'h2'))
    outdir = os.path.join(TMP, 'out', work)
    have = sorted(int(f[:-5]) for f in os.listdir(outdir) if f.endswith('.json')) if os.path.isdir(outdir) else []
    todo = [c for c in ([int(x) for x in chapters] if chapters else have)]
    bodies, li_all = [], []
    missing_verses, missing_notes = [], []
    offset = 0
    for ch in sorted(todo):
        body, refs = build_chapter(work, ch, ru, missing_verses, missing_notes, offset)
        bodies.append(body)
        if refs:
            lis = re.findall(r'<li>.*?</li>', refs, re.S)
            li_all.extend(lis)
            offset += len(lis)
    if missing_verses:
        raise ValueError('нет стихов в jp-ni: ' + ', '.join(missing_verses))
    if missing_notes:
        raise ValueError('нет сносок: ' + ', '.join(f'{c}:{k}' for c, k in missing_notes))
    body = '\n'.join(bodies)
    references = ('<ol>' + ''.join(li_all) + '</ol>\n' if li_all else '') + f'<p>{source_line(work)}</p>'
    os.makedirs(os.path.join(TMP, 'build'), exist_ok=True)
    base = os.path.join(TMP, 'build', work)
    open(base + '.body.html', 'w', encoding='utf-8').write(body)
    open(base + '.references.html', 'w', encoding='utf-8').write(references)
    print(f'{work}: глав {len(bodies)}, body {len(body)} символов, references {len(references)}')

    if is_partial:
        return
    meta = META[work]
    ru_path = REFS[work][0]
    yaml = [
        f'# Ириней Лионский, «{meta["title"]}»: японский перевод.',
        f'# Сборка: script/translations/iren-ja/assemble.py {work}',
        'lang: ja',
        'list: Ir2A_リヨンのエイレナイオス2世紀',
        'folders:',
        '  - { path: "論争", priority: 1 }',
        '  - { path: "カテキズム", priority: 2 }',
        '  - { path: "その他", priority: 3 }',
        'pages:',
        f'  - src: {json.dumps(ru_path, ensure_ascii=False)}',
    ]
    yaml += [
        f'    path: {json.dumps(meta["path"], ensure_ascii=False)}',
        f'    title: {json.dumps(meta["title"], ensure_ascii=False)}',
        f'    title_sub: {json.dumps(meta["title_sub"], ensure_ascii=False) if meta["title_sub"] else ""}',
        f'    meta_desc: {json.dumps(meta["meta_desc"], ensure_ascii=False)}',
        f'    menu: {{ parent: "{meta["parent"]}", title: {json.dumps(meta.get("menu_title", meta["title"]), ensure_ascii=False)}, priority: {meta["priority"]} }}',
        '    body: |-',
        *('      ' + line for line in body.splitlines()),
        '    references: |-',
        *('      ' + line for line in references.splitlines()),
    ]
    out = os.path.join(ROOT, 'db', 'translations', 'ja', f'ir_{work}.yml')
    open(out, 'w', encoding='utf-8').write('\n'.join(yaml) + '\n')
    print('YAML:', out)


def main():
    work = sys.argv[1]
    chapters = sys.argv[2:]
    build_work(work, chapters=chapters or None, is_partial=bool(chapters))


if __name__ == '__main__':
    main()
