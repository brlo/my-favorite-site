#!/bin/bash
# Деплой bibleox.
#
#   bash bin/bib_deploy.sh            деплой; замок берётся сам
#   bash bin/bib_deploy.sh --status   кто держит замок (0 — свободен, 1 — занят, 4 — нет связи)
#   bash bin/bib_deploy.sh --force    снять замок, даже если он ещё не просрочен
#   bash bin/bib_deploy.sh --help     эта справка
#
# Замок живёт на сервере (`~/.deploy.lock`), а не в локальном `tmp/`: он общий для
# всех машин и сессий, а `mkdir` на сервере атомарен — два одновременных запуска не
# могут взять его оба. Замок старше BIB_DEPLOY_LOCK_TTL минут (по умолчанию 30)
# считается забытым: агент умер посреди деплоя. Снимается автоматически при любом
# исходе, в том числе при Ctrl-C и при 502 от сайта.
#
# Переменные: BIB_REMOTE (хост, по умолчанию bibleox), BIB_DEPLOY_LOCK_TTL (минуты),
# BIB_DEPLOY_OWNER (подпись в замке), BIB_DEPLOY_LOCK (путь замка на сервере).

set -uo pipefail

REMOTE="${BIB_REMOTE:-bibleox}"
TTL_MIN="${BIB_DEPLOY_LOCK_TTL:-30}"
OWNER_NAME="${BIB_DEPLOY_OWNER:-$(hostname -s 2>/dev/null || hostname):$(whoami)}"
LOCK="${BIB_DEPLOY_LOCK:-~/.deploy.lock}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOKEN="$(date -u +%s)-$$-${RANDOM}"
HAVE_LOCK=0
FORCE=0

case "$TTL_MIN" in
  '' | *[!0-9]*)
    echo "BIB_DEPLOY_LOCK_TTL должен быть числом минут, а не '$TTL_MIN'." >&2
    exit 2
    ;;
esac

# Замок удаляется через rm -rf: пустой или корневой путь недопустим.
case "$LOCK" in
  '' | '/' | '~' | '~/' | '.' | '..')
    echo "BIB_DEPLOY_LOCK указывает на недопустимый путь: '$LOCK'." >&2
    exit 2
    ;;
esac

usage() {
  sed -n '2,16p' "$0" | sed -e 's/^# \{0,1\}//' -e '/^$/d'
}

say() { printf '%s\n' "$*"; }

# ssh без tty и с таймаутом: замковые команды не должны ждать пароль и висеть.
# stderr нужен для диагностики, поэтому в /dev/null не уводим.
remote() { ssh -o ConnectTimeout=10 "$REMOTE" "$@"; }
remote_q() { remote "$@" 2>/dev/null; }

lock_exists() { remote_q "test -d $LOCK"; }

lock_age_min() {
  remote_q "now=\$(date +%s); mt=\$(stat -c %Y $LOCK 2>/dev/null || echo \$now); age=\$((now - mt)); [ \$age -lt 0 ] && age=0; echo \$((age / 60))"
}

lock_owner() { remote_q "cat $LOCK/owner 2>/dev/null"; }

# Возвращает 0, если замок наш. Пишем owner отдельной командой: между mkdir и
# записью подписи замок уже занят, и это правильно.
acquire_lock() {
  local started info
  started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  info="$(
    printf 'owner: %s\nstarted: %s\ncommit: %s\npurpose: %s\n' \
      "$OWNER_NAME" "$started" \
      "$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo '?')" \
      "deploy origin/main"
  )"
  if ! remote_q "mkdir $LOCK"; then
    return 1
  fi
  printf '%s\n' "$info" | remote_q "cat > $LOCK/owner"
  printf '%s\n' "$TOKEN" | remote_q "cat > $LOCK/token"
  if ! remote_q "test -s $LOCK/token"; then
    # Связь оборвалась между mkdir и записью: не оставляем замок без подписи.
    remote_q "rm -rf $LOCK"
    return 1
  fi
  HAVE_LOCK=1
  return 0
}

release_lock() {
  [ "$HAVE_LOCK" = 1 ] || return 0
  # Снимаем только свой замок: после --force или TTL в каталоге может лежать чужой.
  remote_q "if [ \"\$(cat $LOCK/token 2>/dev/null)\" = '$TOKEN' ]; then rm -rf $LOCK; fi" || true
  HAVE_LOCK=0
}

claim_lock() {
  local age owner
  if acquire_lock; then
    say "Замок взят: $OWNER_NAME"
    return 0
  fi

  age="$(lock_age_min)"
  owner="$(lock_owner)"
  if [ -z "$age" ]; then
    say "Нет связи с $REMOTE — проверить ssh."
    return 4
  fi
  if [ "$FORCE" != 1 ] && [ "$age" -lt "$TTL_MIN" ]; then
    say "Деплой уже идёт: замок занят ${age} мин (TTL ${TTL_MIN} мин)."
    [ -n "$owner" ] && printf '%s\n' "$owner" | sed 's/^/  /'
    say "Ничего не делаю. Состояние: bash bin/bib_deploy.sh --status; снять замок: --force."
    return 3
  fi

  if [ "$FORCE" = 1 ]; then
    say "Снимаю чужой замок по --force (возраст ${age} мин)."
  else
    say "Замок просрочен (${age} мин > TTL ${TTL_MIN} мин) — считаю забытым и снимаю."
  fi
  remote_q "rm -rf $LOCK"
  if acquire_lock; then
    say "Замок взят: $OWNER_NAME"
    return 0
  fi
  say "Не удалось взять замок: его перехватил другой процесс. Повторите позже."
  return 3
}

cmd_status() {
  local age owner
  if ! remote_q "true"; then
    say "Нет связи с $REMOTE."
    return 4
  fi
  if ! lock_exists; then
    say "Замок свободен."
    return 0
  fi
  age="$(lock_age_min)"
  owner="$(lock_owner)"
  say "Замок занят ${age} мин (TTL ${TTL_MIN} мин)."
  [ -n "$owner" ] && printf '%s\n' "$owner" | sed 's/^/  /'
  if [ "${age:-0}" -ge "$TTL_MIN" ]; then
    say "Замок просрочен: деплой можно запускать (скрипт снимет его сам) или снять через --force."
  fi
  return 1
}

deploy() {
  say "Деплой $REMOTE (origin/main)."
  if ! remote -t 'bash -ic "bib_update_code && bib_restart && bib_cache_clear"'; then
    say "Команды деплоя на сервере завершились ошибкой."
    return 1
  fi

  local attempt resp
  for attempt in $(seq 1 15); do
    say "Проверка сайта, попытка $attempt..."
    resp="$(curl --max-time 10 --write-out '%{http_code}' --silent --output /dev/null \
      'https://bibleox.com/ru/ru/gen/1/' || true)"
    if [ "$resp" = "200" ]; then
      say "Сайт отвечает 200. Задеплоено."
      return 0
    fi
    say "Сайт не ответил 200 (код: ${resp:-нет ответа})."
    sleep 5
  done

  say "Сайт не дождались. Часто это медленная пересборка ассетов: подождать и проверить"
  say "https://bibleox.com/ руками, логи: ssh $REMOTE 'sudo docker logs --tail 50 bibleox'"
  return 1
}

case "${1:-}" in
  --status)
    cmd_status
    exit $?
    ;;
  --force)
    FORCE=1
    ;;
  --help | -h)
    usage
    exit 0
    ;;
  '')
    ;;
  *)
    say "Неизвестный аргумент: $1"
    usage >&2
    exit 2
    ;;
esac

trap release_lock EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! remote_q "true"; then
  say "Нет связи с $REMOTE — проверить ssh."
  exit 4
fi

claim_lock
status=$?
if [ "$status" != 0 ]; then
  exit "$status"
fi

deploy
exit $?
