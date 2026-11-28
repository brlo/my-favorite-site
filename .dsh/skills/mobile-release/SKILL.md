---
name: mobile-release
description: "Выпуск Android-приложения Bibleox: поднять versionCode/versionName, прогнать тесты, собрать подписанный APK, проверить версию и подпись, выложить APK и обновить /apk/version.json."
whenToUse: "Когда просят собрать APK, выпустить новую версию Android-приложения Bibleox или выложить обновление приложения на сервер."
---

# Выпуск Android-приложения Bibleox

Полная процедура с командами и откатом — `docs/mobile-release.md`. Здесь —
порядок, обязательные проверки и границы. Ничего не выкладывай на прод без
явного подтверждения пользователя на конкретную версию.

## Границы

- Сборка и проверка — локально, это безопасно.
- `scp` в `/var/www/apk` и `ssh bibleox` меняют прод. Сначала покажи версию,
  `versionCode`, размер и SHA-256, дождись подтверждения. Не склеивай сборку
  и выкладку в одну команду.
- APK в git не добавляется (`mobile/apk/` в `.gitignore`). В git — только
  версии.

## 1. Версия

- `mobile/package.json`: `version` → X.Y.Z (patch, если не сказано иначе).
- `mobile/android/app/build.gradle`: `versionCode` → предыдущий + 1,
  `versionName` → тот же X.Y.Z.
- Версии в `package.json`, `versionName` и имени APK должны совпадать:
  `__APP_VERSION__` из `package.json` участвует в проверке обновлений.
- `versionCode` обязан расти, иначе Android не установит обновление.
- `mobile/package-lock.json` не трогать: там версия исторически отстаёт.

## 2. Тесты и сборка

```bash
cd mobile
npm test
sh scripts/build-apk.sh
```

Сборка идёт в Docker `ghcr.io/cirruslabs/android-sdk:36` около 4 минут. Её
можно запустить в фоне, но не начинай выкладку до успешного завершения.
Keystore не пересоздавать: другой ключ сломает обновления.

## 3. Проверка APK

```bash
cd mobile
APK=apk/bibleox-X.Y.Z.apk
shasum -a 256 "$APK"
docker run --rm --platform linux/amd64 -v "$PWD/apk":/apk \
  ghcr.io/cirruslabs/android-sdk:36 bash -lc '
    BT=/opt/android-sdk-linux/build-tools/36.0.0
    $BT/aapt dump badging /apk/bibleox-X.Y.Z.apk | head -1
    $BT/apksigner verify --print-certs /apk/bibleox-X.Y.Z.apk | grep "SHA-256"
  '
```

Проверь: `versionCode`/`versionName` совпадают с `build.gradle`; SHA-256
сертификата совпадает с предыдущим APK (`apksigner verify --print-certs` на
нём). Если подпись другая — стоп.

## 4. Коммит и пуш

```bash
git add mobile/package.json mobile/android/app/build.gradle
git commit -m "Приложение X.Y.Z"
```

Пуш в `main` — только если пользователь это разрешил. Выкладка APK не требует
деплоя сайта (`bin/bib_deploy.sh` не нужен).

## 5. Выкладка — только после подтверждения

Порядок строгий: APK → симлинк → `version.json` последним.

```bash
scp mobile/apk/bibleox-X.Y.Z.apk bibleox:/var/www/apk/
ssh bibleox 'cd /var/www/apk && ln -sfn bibleox-X.Y.Z.apk bibleox-latest.apk'
# version.json подготовить локально в mobile/apk/version.json, затем:
scp mobile/apk/version.json bibleox:/var/www/apk/version.json.new
ssh bibleox 'cd /var/www/apk && mv version.json.new version.json'
```

`bibleox-latest.apk` — симлинк для страницы `/app`; без него сайт отдаёт
старую версию. `version.json` — для автообновления. Старые APK не удалять:
они нужны для отката.

## 6. Проверка после выкладки

```bash
for base in https://bibleox.com https://cdn.bibleox.com https://in.bibleox.com:8443; do
  echo "== $base"
  curl -fsS "$base/apk/version.json"
  curl -fsSI "$base/apk/bibleox-X.Y.Z.apk" | grep -Ei 'HTTP/|content-length'
  curl -fsSI "$base/apk/bibleox-latest.apk" | grep -Ei 'HTTP/|content-length'
done
```

`version.json` отдаётся с `no-store`, кэш чистить не нужно. Затем проверить на
устройстве установку поверх старой версии и первый запуск (диалог языка,
RTL, ru/en/ar/ja/zh-Hans).

## Откат

Вернуть симлинк и предыдущий `version.json` (сохранить его как
`version.json.prev` до замены). Команды — в `docs/mobile-release.md`.
