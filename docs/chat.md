# Чат: сайт, API и Android-приложение

**Статус:** канон. Описывает, как устроен чат Bibleox: веб-страница,
JSON API для приложения, комнаты, идентичность и WebSocket.

## Что где

| Часть | Где |
|---|---|
| Веб-чат | `app/controllers/chat/*`, `app/views/chat/*`, `app/javascript/controllers/chat_controller.js` |
| Модели | `app/models/chat/{room,member,message,reaction,read}.rb` |
| API для приложения | `app/controllers/api/chat/*`, маршруты `/api/chat/*` |
| WebSocket | `app/channels/application_cable/connection.rb`, `app/channels/chat_channel.rb`, `app/services/chat/cable_ticket.rb` |
| Приложение | `mobile/src/lib/chat.js`, `chat-socket.js`, `chat-format.js`, `mobile/src/views/ChatView.vue` |
| Шлюз в Индии | `sys_config/india-gateway/` (location `/cable`) |

## Идентичность

- **Сайт.** Зарегистрированный пользователь — по сессии, гость — по подписанной
  cookie `chat_gid`. Гость создаётся лениво при первом сообщении.
- **Приложение.** Куки сайта в нативном HTTP не работают. Приложение хранит
  `chat_token` в `localStorage`, сервер — только `digest` в
  `chat_members.guest_token_digest`. Токен приходит один раз из
  `POST /api/chat/session` и передаётся в заголовке `X-Chat-Token`.
- **Модерация.** Гость и пользователь без подтверждённой почты пишут со
  статусом `pending`: сообщение видят автор и модераторы. Ответ модератора
  на скрытое сообщение по умолчанию тоже личный (`visibility = direct`).
- Привязки аккаунта сайта к токену устройства пока нет — это следующий шаг,
  если понадобится переносить гостевую историю в аккаунт.

## Комнаты

Таблица `chat_rooms` (slug, title, titles, settings). Сообщения, прочтение и
потоки WebSocket привязаны к комнате. Сейчас на сайте используется общая
комната `general`; приложение показывает все комнаты из базы.

Создать или переименовать комнату:

```sh
docker exec bibleox bash -lc 'cd /app && bin/rails "chat:rooms:upsert[questions,Вопросы]"'
docker exec bibleox bash -lc 'cd /app && bin/rails "chat:rooms:list"'
```

`titles` — необязательные названия на языках интерфейса:
`{"ru" => "Молитва", "en" => "Prayer"}`; если языка нет, берётся `title`.

Прочитанное хранится в `chat_reads` (участник + комната +
`last_read_message_id`). Старая колонка `chat_members.last_read_message_id`
остаётся для веб-чата и дублирует общую комнату.

## JSON API

Без локали в адресе, ответы JSON. Все, кроме `session` и `i18n`, требуют
`X-Chat-Token`. Язык интерфейса передаётся параметром `locale` (приложение
делает это в каждом запросе).

| Метод | Адрес | Назначение |
|---|---|---|
| POST | `/api/chat/session` | выдать/подтвердить гостевой токен, вернуть комнаты |
| GET | `/api/chat/i18n?locale=ru` | подписи экрана на 24 языках сайта |
| GET | `/api/chat/rooms` | список комнат с непрочитанным |
| GET | `/api/chat/rooms/:slug/messages` | лента; `before`, `after`, `limit` |
| POST | `/api/chat/rooms/:slug/messages` | отправить (`body` — документ TipTap) |
| POST | `/api/chat/rooms/:slug/read` | отметить прочитанным до `id` |
| GET | `/api/chat/unread` | общий счётчик и по комнатам |
| POST | `/api/chat/cable_ticket` | короткоживущий тикет для WebSocket |
| PATCH | `/api/chat/messages/:id` | редактировать своё |
| DELETE | `/api/chat/messages/:id` | удалить своё или модератором |
| POST | `/api/chat/messages/:id/react` | поставить/снять реакцию |
| POST | `/api/chat/messages/:id/approve` | опубликовать скрытое |
| POST | `/api/chat/messages/:id/translate` | перевод сообщения |

Ошибки: `{ "error": "<код>", "code": "<код>" }`; у лимита есть
`retry_after`. Коды: `unauthorized`, `forbidden`, `banned`, `muted`, `closed`,
`invalid_body`, `too_long`, `rate_limited`, `too_many_requests`,
`cant_translate`, `translate_failed`, `not_found`.

Запись (создание, реакции, удаление) приложение отправляет без failover,
чтобы потерянный ответ не продублировал сообщение. Чтение — с failover.

## WebSocket

ActionCable живёт на `/cable`. Приложение не может опереться на cookie,
поэтому меняет токен на тикет:

1. `POST /api/chat/cable_ticket` → `{ticket, ttl}` (Redis, 10 минут).
2. `wss://<текущий маршрут>/cable?ticket=...`.
3. `ApplicationCable::Connection` находит участника по тикету; для Origin
   `https://localhost` (Capacitor) пускает только с тикетом, иначе любой
   локальной странице были бы доступны cookie сайта.
4. `ChatChannel` подписывает на публичный и личный потоки комнаты
   (`room_id` в identifier).

Приложение держит сокет, пока экран чата открыт. При обрыве — переподключение
с новым тикетом; если сокет не поднялся, экран опрашивает API раз в 10 секунд.
После `upsert` приложение перечитывает ленту (в ней могут быть и правки), а
`remove`/`reactions` применяет точечно.

Шлюз в Индии раньше срезал `Upgrade` в общем `location /`; теперь в
`bibleox-gateway-locations.conf` есть отдельный `/cable`. Проверка handshake —
в `sys_config/india-gateway/README.md`. Origin'ы приложения и входов
перечислены в `config.action_cable.allowed_request_origins`
(`production.rb`, `development.rb`).

## Приложение

- Вход — вкладка «Чат» в нижнем меню; на ней бейдж непрочитанных.
- `/chat` — список комнат (если комната одна, сразу открывается она),
  `/chat/:room` — лента.
- Подписи экрана приходят с `GET /api/chat/i18n` и кэшируются в
  `localStorage`; резервный словарь — в `mobile/src/lib/chat.js`. В локальные
  словари приложения добавлен только ключ `chat` (название вкладки).
- Лента, отправка, ответы, реакции, перевод, удаление и одобрение — по правам
  из блока `can` ответа API. Редактирование в приложении пока не выведено.
- Переводы сообщений берутся из `Chat::MessageTranslation` — того же сервиса,
  что и на сайте.
- Чат работает только онлайн; офлайн показывается состояние и кнопка
  «Повторить».

## Выкладка

`bin/bib_deploy.sh` миграции не запускает. Новые таблицы и колонки сначала
накатываются на работающий старый код (они только добавляют), потом деплой:

1. Запушить `main`.
2. На сервере положить только файлы миграций (не трогая остальной код):
   `git fetch origin main` и `git show origin/main:db/migrate/<файл> > db/migrate/<файл>`
   для `20261201120000_create_chat_reads.rb` и
   `20261201130000_add_titles_to_chat_rooms.rb` (или `scp`).
3. `sudo docker exec bibleox bash -lc 'cd /app && bin/rails db:migrate'`;
   проверить `chat_reads` и `chat_rooms.titles`. Старый веб-чат продолжает работать.
4. `bash bin/bib_deploy.sh` — замок, `git reset --hard origin/main`, рестарт.
5. Проверить веб-чат и `GET /api/chat/i18n` (не 404).

Для следующих миграций чата порядок тот же: сначала БД, потом код.

Отдельно от деплоя кода:

- Шлюз: `scp -r sys_config/india-gateway india:/opt/` и
  `sh /opt/india-gateway/install.sh`; проверка `/cable` → `101`
  (сделано 01.12.2026).
- APK: скилл `mobile-release`; выкладка только по подтверждению.
- После выкладки проверить: `/api/chat/session` отвечает, `/chat` на сайте
  по-прежнему открывается, WebSocket через `bibleox.com`, шлюз и CF даёт 101.

## Проверки

```sh
docker exec bibleox bash -lc 'cd /app && bin/rails test test/controllers/api/chat test/models/chat test/controllers/chat'
cd mobile && npm test && npm run build
```
