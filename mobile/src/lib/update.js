// Автообновление APK: приложение спрашивает /apk/version.json на том
// маршруте, который сейчас работает, и предлагает скачать новый файл.
// Установку делает система: APK открывается в браузере, дальше Android
// сам предлагает установить (приложение подписано тем же ключом).
import { reactive } from 'vue'
import { Browser } from '@capacitor/browser'
import { getJSON } from './net.js'
import { route } from './route.js'
import { isNewer } from './version.js'

const CHECK_KEY = 'update_checked_at'
const DISMISS_KEY = 'update_dismissed'
const CHECK_EVERY = 12 * 60 * 60 * 1000

export const update = reactive({
  version: null,
  apk: null,
  notes: null,
  checking: false,
  error: null,
})

function read(key) {
  try {
    return localStorage.getItem(key)
  } catch {
    return null
  }
}

function write(key, value) {
  try {
    localStorage.setItem(key, value)
  } catch {}
}

export function dismissUpdate() {
  if (update.version) write(DISMISS_KEY, update.version)
  update.version = null
}

export function isDismissed(version) {
  return !!version && read(DISMISS_KEY) === version
}

// Не чаще раза в 12 часов, если не force.
export async function checkUpdate({ force = false } = {}) {
  if (update.checking) return null
  if (!force) {
    const at = Number(read(CHECK_KEY) || 0)
    if (Date.now() - at < CHECK_EVERY) return null
  }
  update.checking = true
  update.error = null
  try {
    const data = await getJSON('/apk/version.json')
    write(CHECK_KEY, String(Date.now()))
    if (data?.version && !isDismissed(data.version) && isNewer(data.version, __APP_VERSION__)) {
      update.version = data.version
      update.apk = data.apk || `/apk/bibleox-${data.version}.apk`
      update.notes = data.notes || null
      return update
    }
    update.version = null
    return null
  } catch (e) {
    update.error = e.message || String(e)
    return null
  } finally {
    update.checking = false
  }
}

// Скачивание отдаём браузеру: Android покажет установку сам.
export async function openUpdate() {
  const url = `${route.base}${update.apk || '/apk/'}`
  try {
    await Browser.open({ url })
  } catch {
    window.open(url, '_blank')
  }
}
