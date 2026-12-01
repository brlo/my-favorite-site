#!/usr/bin/env python3
"""Проверка одной главы перевода Иринея (JSON) до сборки.

  python3 script/translations/iren-ja/check.py b1 00 [01 ...]
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TMP = os.environ.get('IREN_JA_TMP', os.path.join(ROOT, 'tmp', 'iren_ja'))
sys.path.insert(0, HERE)

from prep import WORKS, parse_simple, read_page  # noqa: E402
from assemble import BPL, NPL, CYR, resolve_refs  # noqa: E402

ERRORS = []


def err(msg):
    ERRORS.append(msg)


def main():
    work = sys.argv[1]
    chapters = sys.argv[2:]
    w = WORKS[work]
    ru = parse_simple(read_page(w['ru']), w.get('heading', 'h2'))
    for chs in chapters:
        ch = int(chs)
        path = os.path.join(TMP, 'out', work, f'{ch:02d}.json')
        if not os.path.exists(path):
            err(f'{work}/{ch}: нет файла {path}')
            continue
        try:
            data = json.load(open(path, encoding='utf-8'))
        except json.JSONDecodeError as e:
            err(f'{work}/{ch}: невалидный JSON: {e}')
            continue
        ru_ch = next(c for c in ru if c['num'] == ch)
        if data.get('chapter') != ch:
            err(f'{work}/{ch}: chapter={data.get("chapter")}')
        paras = data.get('paras') or []
        if len(paras) != len(ru_ch['paras']):
            err(f'{work}/{ch}: абзацев {len(paras)}, в RU {len(ru_ch["paras"])}')
        notes = data.get('notes') or {}
        used = []
        for i, p in enumerate(paras, 1):
            if not isinstance(p, str) or not p.strip():
                err(f'{work}/{ch}: пустой абзац {i}')
                continue
            if CYR.search(p):
                err(f'{work}/{ch}: кириллица в абзаце {i}: {CYR.search(p).group()} …')
            for key in NPL.findall(p):
                if key not in notes:
                    err(f'{work}/{ch}: нет сноски {key!r} (абзац {i})')
                elif key not in used:
                    used.append(key)
            try:
                missing = []
                resolve_refs(p, missing)
                if missing:
                    err(f'{work}/{ch}: нет стихов в Bible-переводе: {missing} (абзац {i})')
            except ValueError as e:
                err(f'{work}/{ch}: {e} (абзац {i})')
            if re.search(r'<[^>]+>', p):
                err(f'{work}/{ch}: HTML-тег в абзаце {i} — разметку добавляет сборщик')
        for key in notes:
            if key not in used:
                err(f'{work}/{ch}: сноска {key!r} не используется')
            if CYR.search(str(notes[key])):
                err(f'{work}/{ch}: кириллица в сноске {key!r}: {CYR.search(str(notes[key])).group()} …')
        if ch == 0 and len(paras) == len(ru_ch['paras']):
            print(f'{work}/{ch}: ок — {len(paras)} абзацев, сносок {len(used)}')
        else:
            print(f'{work}/{ch}: абзацев {len(paras)}/{len(ru_ch["paras"])}, сносок {len(used)}')

    if ERRORS:
        print('\nПРОБЛЕМЫ:')
        for e in ERRORS:
            print(' -', e)
        sys.exit(1)
    print('\nпроблем 0')


if __name__ == '__main__':
    main()
