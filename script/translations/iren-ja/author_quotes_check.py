#!/usr/bin/env python3
"""Проверка соответствия цитат авторской страницы ja-переводам трудов Иринея.

  python3 script/translations/iren-ja/author_quotes_check.py tmp/iren_ja/author/out/qa.json [...]

Для каждой цитаты: `loc` (b<книга>/<глава>/<абзац>) должен существовать,
`text` без тегов — дословно входить в соответствующий абзац ja-перевода
(с учётом удалённых маркеров {{N:…}}/{{B:…}}), без кириллицы.
"""
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TMP = os.environ.get('IREN_JA_TMP', os.path.join(ROOT, 'tmp', 'iren_ja'))

MARK = re.compile(r'\{\{[^}]*\}\}')
TAG = re.compile(r'<[^>]+>')
CYR = re.compile(r'[А-Яа-яЁё]')

PARS = {}
for f in glob.glob(os.path.join(TMP, 'out', 'b?', '*.json')):
    work = os.path.basename(os.path.dirname(f))
    ch = int(os.path.basename(f)[:-5])
    PARS[(work, ch)] = json.load(open(f, encoding='utf-8'))['paras']
for f in glob.glob(os.path.join(TMP, 'out', 'dem', '*.json')):
    ch = int(os.path.basename(f)[:-5])
    PARS[('dem', ch)] = json.load(open(f, encoding='utf-8'))['paras']


def clean(s):
    """Плоский текст для сверки: без маркеров {{…}}, без HTML-тегов, без пробелов.

    Теги снимаются с обеих сторон, иначе цитата с зеркальной разметкой
    <strong>/<mark> не может совпасть дословно ни с каким абзацем. Сама разметка
    проверяется отдельно (баланс тегов), текст — по-прежнему дословно.
    """
    s = TAG.sub('', MARK.sub('', s))
    return re.sub(r'\s+', '', s.replace('（）', '').replace('（ ）', ''))


def markup_errors(s):
    """Незакрытые/пересекающиеся теги и вложенность mark внутри strong."""
    errs = []
    stack = []
    for m in re.finditer(r'<(/?)(strong|mark)>', s):
        closing, name = m.group(1), m.group(2)
        if not closing:
            if name == 'mark' and (not stack or 'strong' not in stack):
                errs.append('mark вне strong')
            stack.append(name)
        else:
            if not stack or stack[-1] != name:
                errs.append(f'незакрытый/пересекающийся </{name}>')
                if name in stack:
                    stack.remove(name)
            else:
                stack.pop()
    if stack:
        errs.append('не закрыто: ' + ','.join(stack))
    return errs


def check(path):
    data = json.load(open(path, encoding='utf-8'))
    bad = 0
    total = 0
    for q, item in sorted(data.items(), key=lambda kv: int(kv[0])):
        parts = item.get('parts') or []
        if not parts:
            print(f'{path}: q{q}: нет parts')
            bad += 1
            continue
        for p in parts:
            total += 1
            loc = p.get('loc', '')
            text = p.get('text', '')
            m = re.fullmatch(r'(b\d|dem)/(\d+)/(\d+)', loc)
            if not m:
                print(f'{path}: q{q}: плохой loc {loc!r}')
                bad += 1
                continue
            key = (m.group(1), int(m.group(2)))
            idx = int(m.group(3))
            paras = PARS.get(key)
            if not paras or idx >= len(paras):
                print(f'{path}: q{q}: нет абзаца {loc}')
                bad += 1
                continue
            if CYR.search(TAG.sub('', text)):
                print(f'{path}: q{q}: кириллица в тексте')
                bad += 1
            if '{{' in text:
                print(f'{path}: q{q}: маркер {{{{…}}}} в тексте')
                bad += 1
            for err in markup_errors(text):
                print(f'{path}: q{q}: разметка в {loc}: {err}')
                bad += 1
            if clean(text) not in clean(paras[idx]):
                print(f'{path}: q{q}: текст не совпадает с {loc} дословно')
                bad += 1
    print(f'{path}: цитат {len(data)}, частей {total}, проблем {bad}')
    return bad


def main():
    paths = sys.argv[1:]
    if not paths:
        sys.exit('usage: author_quotes_check.py <out.json> [...]')
    bad = sum(check(p) for p in paths)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
