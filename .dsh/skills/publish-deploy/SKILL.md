---
name: publish-deploy
description: "Деплой bibleox и запись на прод: пуш в main, bin/bib_deploy.sh с замком, обновление статьи и импорт партии YAML через docker exec -i, проверки и откат."
whenToUse: "Когда просят «задеплой», «выложить на прод», «обнови статью на проде» или «импортируй партию на проде»."
---

# Публикация и деплой bibleox

Прод — https://bibleox.com/, `ssh bibleox`. Канон: AGENTS.md («Прод и деплой», «Работа с контентом»,
«Коммиты»), `docs/translations.md`, `docs/quotes-quality.md`, `docs/quotes-section.md`; здесь — порядок и проверки.

## Границы

- Деплой и любая запись на прод — только по явному подтверждению с названной
  операцией (какой коммит, какие страницы/YAML). Покажи и дождись ответа.
- Подготовку и выкладку не склеивай в одну команду: при отказе не должно
  выполниться ничего. Не коммить и не пушить без команды; ИИ в коммитах не упоминать.
- Чужие незакоммиченные файлы (`db/translations/`, mobile) не коммитить,
  не импортировать и не деплоить: на сервере деплой делает `git reset --hard origin/main`;
  прод-импорт сериализуется с деплоем — `git reset --hard` и рестарт puma рвут
  чужие прод-runner'ы.

## 1. Перед деплоем

```bash
git fetch origin main
git status --short
git log --oneline origin/main..HEAD   # пусто = всё запушено
git push origin main                  # если есть что пушить и это согласовано
bash bin/bib_deploy.sh --status
```

- На сервере деплой делает `git reset --hard origin/main`: сначала `git push origin main`,
  иначе задеплоится старое; непушенные коммиты на прод не попадут.
- `--status`: 0 — свободен, 1 — занят (владелец и возраст), 4 — нет ssh; у `--status`
  код 1 не означает ошибку связи, не склеивай `--status && bib_deploy.sh`.
- Замок — серверный `~/.deploy.lock`, берёт его сам скрипт; руками `tmp/deploy.lock`
  не заводить (старый протокол отменён). TTL 30 мин (`BIB_DEPLOY_LOCK_TTL`) — только
  признак забытого замка, не крутить его, чтобы обойти чужой.

## 2. Деплой — после подтверждения

```bash
bash bin/bib_deploy.sh
```

На сервере: `bib_update_code && bib_restart && bib_cache_clear`, потом опрос
`https://bibleox.com/ru/ru/gen/1/`: 15 попыток по 5 с (~2.5 мин).

Коды: 0 — сайт 200, замок снят; 1 — команды на сервере упали или сайт не ответил
200 (замок снят); 3 — замок занят (показан владелец) или перехвачен, ничего не
сделано; 4 — нет связи с `bibleox`; 2 — ошибка аргумента/TTL/пути замка; 130/143 —
прерывание, замок снят.

`--force` снимает чужой замок и **сразу продолжает деплой**, это не «только разблокировать».
Только для просроченного/мёртвого замка и после подтверждения (просроченный скрипт снимает сам).

## 3. После деплоя — проверки

```bash
curl -fsS -o /dev/null -w '%{http_code}\n' https://bibleox.com/ru/ru/gen/1/
curl -fsSI https://bibleox.com/<путь-изменённой-страницы> | head -1
```

Живые изменённые страницы: 200, нет плейсхолдеров `[[ru:`/`[[en:`, работают ссылки, якоря и вкладки; статику отдаёт `res.bibleox.com`.

## 4. Импорт партии на проде

Порядок: YAML уже в `origin/main` → деплой (п. 2) кладёт его в `/app` → импорт.
YAML на сервер не копируй; runner-скрипт доставляется через stdin:

```bash
ssh bibleox 'sudo docker exec -i bibleox bash -lc "cat > /app/tmp/x.rb && chown 1000:1001 /app/tmp/x.rb"' < tmp/x.rb
ssh bibleox 'sudo docker exec bibleox bash -lc "cd /app && bin/rails runner tmp/x.rb"'
```

Импорт — сначала `DRY_RUN=1` на проде, затем запись; существующие страницы без
`update: true` молча пропускаются:

```bash
ssh bibleox 'sudo docker exec bibleox bash -lc "cd /app && bin/rails pages:import_translations FILE=db/translations/<lang>/<file>.yml DRY_RUN=1"'
ssh bibleox 'sudo docker exec bibleox bash -lc "cd /app && bin/rails pages:import_translations FILE=db/translations/<lang>/<file>.yml PUBLISH=1"'
```

После импорта: перелинковка при `[[ru:…]]`/`[[en:…]]` — `bin/rails pages:relink_translations LANG=<lang> LIST=<list>`;
обложки — `bin/rails runner script/translations/copy_covers.rb <lang> [list]`; «золотые» пункты меню зеркалировать с RU по `group_lang_id`;
сверить число страниц с эталоном по `group_lang_id` и `md5(body)` прод-БД с локальной; проверить `is_published`, живые 200, отсутствие `[[`.

Порядок — `docs/quotes-quality.md` («Выкладка партии»), `docs/quotes-section.md`; импорт статьи — `docs/translations.md`.

## 5. Обновление отдельной статьи

Статья вне YAML: текст собирается от выгрузки прод-`body`, перед записью сверить
md5 (читатели правят на сайте). `page_update.rb` едет с деплоем; новое тело — в
stdin, старое сохраняется в бэкап:

```bash
ssh bibleox "sudo docker exec -i bibleox bash -lc 'cd /app && bin/rails runner script/translations/page_update.rb <lang> <path> tmp/backup.html'" < new.html
```

Путь бэкапа назвать пользователю; на хосте он же — `/projects/bibleox/tmp/backup.html` (bind-mount).
Затем `curl` живой страницы; `REFS=tmp/refs.html` заменяет и примечания (старые — в `backup.html.refs`).
Подробно — `docs/translations.md`, «Обновление отдельной статьи на проде».

## 6. 502 / «сайт не дождались»

- Код 1 с 502 — при рестарте puma пересобирает ассеты дольше ретраев. Подожди
  2–5 минут и проверь `curl -fsSI https://bibleox.com/` руками.
- Логи: `ssh bibleox 'sudo docker logs --tail 50 bibleox'`. Проверь, что контейнер поднят и в логах нет ошибок приложения/ассетов;
  повторный деплой сразу не гоняй — он снова перезапустит puma. Замок снят при любом исходе, другой агент может начать деплой:
  сообщи статус. Откат — если после ожидания сайт не поднялся и в логах ошибка нового коммита.

## 7. Откат

- Код: `git revert <плохой-коммит>`, пуш в `main`, снова `bash bin/bib_deploy.sh` —
  только по подтверждению, это запись на прод.
- Страница: `ssh bibleox 'cat /projects/bibleox/tmp/backup.html' > tmp/old.html`,
  затем команда из п. 5 с бэкапом `tmp/backup-before-rollback.html` и `< tmp/old.html` (исходный бэкап не затирать).
- После отката — те же 200 и md5; сообщи, что откатили (коммит/страницы), откуда бэкап и что проверено.
  Детали — AGENTS.md, `docs/translations.md`, `docs/quotes-quality.md`.
