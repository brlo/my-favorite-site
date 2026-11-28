# Выпуск Android-приложения

**Статус:** канон (действующая процедура; правится вместе с кодом).

Приложение — Capacitor + Vue, APK собирается в Docker скриптом
`mobile/scripts/build-apk.sh`. В командах ниже `X.Y.Z` — версия релиза, `PREV` —
предыдущая версия, `13` — пример `versionCode`. В репозиторий APK не попадает (`mobile/apk/`
в `.gitignore`).

## Что где лежит

| Артефакт | Путь | Назначение |
|---|---|---|
| APK версии | `mobile/apk/bibleox-X.Y.Z.apk` | файл для выкладки |
| `version.json` | `/var/www/apk/version.json` на сервере | автообновление в приложении |
| `bibleox-latest.apk` | `/var/www/apk/bibleox-latest.apk` | симлинк для страницы `/app` |

Автообновление (`mobile/src/lib/update.js`) сравнивает `version` из
`/apk/version.json` с `__APP_VERSION__` — версией из `mobile/package.json`.
Поэтому **три версии должны совпадать**: `package.json`, `versionName` в
`build.gradle` и имя APK. `versionCode` — целое, всегда больше предыдущего,
иначе Android не установит обновление.

## 1. Версия и тесты

```bash
cd mobile
# package.json: version → X.Y.Z
# android/app/build.gradle: versionCode → +1, versionName → X.Y.Z
npm test
```

`mobile/package-lock.json` исторически отстаёт по версии; править его ради
релиза не нужно.

## 2. Сборка

```bash
cd mobile
sh scripts/build-apk.sh        # ~4 минуты, качает/использует образ android-sdk:36
```

Скрипт собирает web, делает `cap sync android`, собирает и подписывает
release APK. Ключ `android/bibleox-release.keystore` и
`android/keystore.properties` не в git — **не пересоздавать**: APK с другим
ключом не встанет поверх установленного.

## 3. Проверка APK

```bash
cd mobile
APK=apk/bibleox-X.Y.Z.apk
ls -lh "$APK"
shasum -a 256 "$APK"

docker run --rm --platform linux/amd64 -v "$PWD/apk":/apk \
  ghcr.io/cirruslabs/android-sdk:36 bash -lc '
    BT=/opt/android-sdk-linux/build-tools/36.0.0
    $BT/aapt dump badging /apk/bibleox-X.Y.Z.apk | head -1
    $BT/apksigner verify --print-certs /apk/bibleox-X.Y.Z.apk | grep "SHA-256"
  '
```

- `versionCode`/`versionName` в выводе `aapt` должны совпасть с
  `build.gradle`.
- SHA-256 сертификата подписи должен совпадать с предыдущим APK. Сверять с
  живым предыдущим файлом, а не с захардкоженным значением:

```bash
docker run --rm --platform linux/amd64 -v "$PWD/apk":/apk \
  ghcr.io/cirruslabs/android-sdk:36 bash -lc \
  '/opt/android-sdk-linux/build-tools/36.0.0/apksigner verify --print-certs /apk/bibleox-PREV.apk | grep "SHA-256"'
```

Если подпись отличается — остановиться: пользователи не смогут обновиться
без удаления приложения.

## 4. Коммит

APK в git не добавлять. Коммитятся только версии:

```bash
git add mobile/package.json mobile/android/app/build.gradle
git commit -m "Приложение X.Y.Z"
```

Перед пушем в `main` — отдельное подтверждение, если его не было.

## 5. Выкладка

**Запись на прод** (`scp`, `ssh bibleox`) — только по явному подтверждению
пользователя с названной версией. Порядок важен: сначала файл, потом симлинк,
`version.json` — последним, чтобы клиенты не увидели ссылку на ещё не
загруженный APK.

```bash
# 1) APK
scp mobile/apk/bibleox-X.Y.Z.apk bibleox:/var/www/apk/

# 2) симлинк для страницы /app
ssh bibleox 'cd /var/www/apk && ln -sfn bibleox-X.Y.Z.apk bibleox-latest.apk && readlink bibleox-latest.apk'

# 3) version.json: сначала локальный файл, затем атомарная замена на сервере
cat > mobile/apk/version.json <<'JSON'
{
  "version": "X.Y.Z",
  "versionCode": 13,
  "apk": "/apk/bibleox-X.Y.Z.apk",
  "notes": "Коротко: что нового"
}
JSON
scp mobile/apk/version.json bibleox:/var/www/apk/version.json.new
ssh bibleox 'cd /var/www/apk && mv version.json.new version.json && cat version.json'
```

Перед заменой можно сохранить предыдущий `version.json` как
`version.json.prev` — он нужен для отката.

## 6. Проверка после выкладки

`version.json` отдаётся с `Cache-Control: no-store`, поэтому чистить кэш
Cloudflare не нужно. Проверить все три входа (прямой, Cloudflare, шлюз):

```bash
for base in https://bibleox.com https://cdn.bibleox.com https://in.bibleox.com:8443; do
  echo "== $base"
  curl -fsS "$base/apk/version.json"
  curl -fsSI "$base/apk/bibleox-X.Y.Z.apk" | grep -Ei 'HTTP/|content-length|last-modified'
  curl -fsSI "$base/apk/bibleox-latest.apk" | grep -Ei 'HTTP/|content-length'
done
```

Дополнительно на устройстве:

- установить APK поверх предыдущей версии — данные и скачанные переводы
  должны сохраниться;
- первый запуск после `clear data` — диалог выбора языка, 24 языка;
- ru/en/ar/ja/zh-Hans, RTL (`ar`, `fa`, `he`);
- «Проверить обновления» в настройках видит новую версию.

## Откат

Старые APK не удалять. Откат — вернуть симлинк и `version.json` на
предыдущую версию:

```bash
ssh bibleox 'cd /var/www/apk && ln -sfn bibleox-PREV.apk bibleox-latest.apk'
scp mobile/apk/version.json.prev bibleox:/var/www/apk/version.json.new
ssh bibleox 'cd /var/www/apk && mv version.json.new version.json'
```

## Частые ошибки

- Забыли поднять `versionCode` — Android не предложит установку.
- `package.json` и `versionName` разошлись — приложение будет бесконечно
  предлагать обновление или не увидит его.
- Загрузили `version.json` раньше APK — клиенты получат 404 на скачивание.
- Забыли `bibleox-latest.apk` — страница `/app` отдаёт старую версию.
- Пересоздали keystore — обновление требует удаления приложения.
- APK добавлен в git — он и так раздаётся с сервера, в репозитории ему не место.
