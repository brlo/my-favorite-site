---
name: translate-library
description: "Перевод святоотеческой библиотеки на язык: два YAML на автора, импорт, обложки, seo_kind, меню по векам, проверка структуры и выкладка по подтверждению."
whenToUse: "Когда просят «перевести отцов на язык», «добавить авторов/труды в библиотеку» или «синхронизировать меню библиотеки»."
---

# Перевод святоотеческой библиотеки

Канон — `docs/library-pipeline.md` (читать первым), меню — `docs/menu-structure.md`,
YAML/текст — `docs/translations.md` и скилл `translate-articles`, состояние языка —
`<lang>-translations.md` (`docs/README.md`). Здесь порядок, проверки и границы.

## Границы

- Конвейер есть: `TranslationImporter` и скрипты ниже; своих «переносчиков меню»,
  «копировальщиков обложек» и «зеркал золота» не писать.
- Локально (dev-БД) — после `DRY_RUN=1`; прод (импорт, деплой) — только по явному
  подтверждению с названной операцией, отдельной командой; порядок — `publish-deploy`.
- Без команды не коммитить; правки пользователя на сайте не перетирать.

## 1. Подготовка

- Язык есть (`config/locales/<lang>.yml`), в `links_<lang>` — пункт «Библиотека» с
  переведённым названием (пустой `path` — заготовка, пока нет страницы). Проверка:
  `docker exec bibleox bash -lc 'cd /app && bin/rails runner script/translations/links_structure.rb LANG=<lang>'`;
  «нет страницы links_<lang>»/«нет названий» — стоп: сначала структура меню
  (`docs/menu-structure.md`, язык в `TITLES`).
- Страница-список — полный перевод RU `church_writers`: `page_type 4`,
  `parent_id = links_<lang>`, тот же `group_lang_id`; `title_sub`, `meta_desc`,
  обложка — с эталона; нет — сначала она, потом авторы.
- Меню-заготовки: папка-век должна быть, иначе импорт скажет «нет раздела» (папка
  создаётся, только если объявлена в `folders:`); недостающее показывает
  `fill_library_menus.rb <lang>` (`docs/menu-structure.md`, п. 9).
- Инвентарь: `library_status.rb <lang> --gaps` — века RU, авторы, труды, покрытие; партия = автор + труды.
- В RU автор — `page_type 4` под списком, труды — `page_type 1` и дети автора; если
  труд лежит прямо под списком (Ерм), автора не выдумывать. Авторская страница —
  полный перевод RU `body`, не пересказ; `title`/`title_sub`/`meta_desc` — с RU,
  имя в `title` первым.

## 2. Два YAML на автора

`db/translations/<lang>/<author>_author.yml`:

```yaml
lang: <lang>
list: <путь списка>
pages:
  - src: <RU-путь автора>
    path: <путь автора>
    title: "..."
    title_sub: "..."      # с RU
    meta_desc: "..."
    menu: { parent: "<папка-век>", title: "...", replace: "<старая заготовка>" }
    copy_cover: true
    body: |-
```

`<author>_works.yml`: `list: <путь автора>`; `folders: [{ path: "<категория>",
priority: 1 }]`; у трудов `menu: { parent: "<категория>" }`. Тогда труды станут
детьми автора (`list: <раздел>` сделал бы их детьми списка), а пункты — в меню автора.

- `menu.parent` должен быть в меню списка/автора; между папками импортёр пункты не
  переносит — правится руками (`docs/translations.md`).
- `seo_kind` — **не ключ YAML** (импортёр не читает): с годами —
  `backfill_seo_kind.rb`, без годов — вручную в админке (расходится по языкам).
- `update: true` — только для существующей; после импорта снять, иначе перетрёт правки.

## 3. Импорт и метаданные

Автор → труды; каждый файл сначала `DRY_RUN=1`, потом `PUBLISH=1` (иначе `is_published` — черновик):

```bash
docker exec bibleox bash -lc 'cd /app && bin/rails pages:import_translations FILE=db/translations/<lang>/<author>_author.yml DRY_RUN=1'
docker exec bibleox bash -lc 'cd /app && bin/rails pages:import_translations FILE=... PUBLISH=1'
```

В dry-run смотреть «создано/путь занят/нет раздела/нет оригинала»; скрипты — в
контейнере (`docker exec bibleox bash -lc 'cd /app && …'`):

| Что | Команда |
|---|---|
| Обложки | `bin/rails runner script/translations/copy_covers.rb <lang> [LIST] [DRY_RUN]` |
| «Золото» | `bin/rails runner script/translations/gold.rb <lang> [--dry]` |
| Меню по векам | `bin/rails runner script/translations/fill_library_menus.rb <lang> [APPLY=1] [RESET=1]` |
| `seo_kind` | `APPLY=1 bin/rails runner script/seo/backfill_seo_kind.rb` |
| Структура | `bin/rails runner script/translations/check_library_structure.rb <lang>` |

- `gold.rb` пишет без `--dry`; `fill_library_menus.rb` без `APPLY=1` — отчёт,
  `RESET=1` (с `APPLY=1`) удаляет пустые заготовки под списком, папки и пункты с
  `path` не трогает. Скрипт знает de/fr (`LISTS`, `FOLDERS`, titles); для нового
  языка его расширяют, не дублируют.
- `backfill_seo_kind.rb` не принимает LANG — проходит все языки; на проде это
  широкая запись только по подтверждению. Авторов без годов —
  `mark_seo_kinds_pass2.rb` или вручную.
- `check_library_structure.rb` берёт путь списка из `LISTS`; языка нет — добавь
  строку. После появления списка путь пункта в `links_<lang>` заполняет
  `links_structure.rb LANG=<lang> APPLY=1`.

## 4. Проверка

- `check_library_structure.rb` — «структура в порядке»; ловит труд под списком,
  пункт труда в меню списка, автора с трудами без меню, дубли.
- `library_status.rb <lang> --gaps` — авторы и труды по векам сходятся с RU.
- 200 на dev (`http://localhost/ru/<lang>/w/<путь>`) и на проде после деплоя;
  переключатель языков ведёт на RU и другие версии.
- В крошках труда автор; `parent_id` = автор; меню автора с трудами (не «Похожие»).
- Якоря `#HH-n`, сноски и ссылки живы; кириллицы нет в `body`, `references` и меню
  (осознанные цитаты/имена — с пользователем).
- Обложка видна, `is_gold` и число авторов по векам = RU, `title_sub` = RU;
  заготовки без страницы — серые, без `path`, не 404.

## 5. Грабли

- Заготовка без `path` заполняется по `title` (или `replace` — старое название) в
  той же папке; если у неё уже есть чужой `path`, будет дубль — сначала сверь меню.
- Обложки: `copy_cover` работает при создании и на машине импорта; скопированная
  в dev обложка на прод не приедет.
- Чужие незакоммиченные YAML: перед импортом `git status --short db/translations/`
  и импортируй только свои файлы.
