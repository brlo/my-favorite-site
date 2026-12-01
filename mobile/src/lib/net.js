import { ref } from 'vue'
import { Capacitor, CapacitorHttp } from '@capacitor/core'
import { Network } from '@capacitor/network'
import { API_BASE } from './config.js'
import { route, loadRoute, setRouteById, routes, routeOrdering } from './route.js'
import { isRouteError, probePassed } from './route-core.js'

export const online = ref(true)
const listeners = new Set()

export function onReconnect(fn) {
  listeners.add(fn)
  return () => listeners.delete(fn)
}

export async function initNetwork() {
  loadRoute()
  try {
    const st = await Network.getStatus()
    online.value = st.connected
  } catch {
    online.value = navigator.onLine
  }
  Network.addListener('networkStatusChange', (st) => {
    const was = online.value
    online.value = st.connected
    if (!was && st.connected) {
      resetRoute()
      listeners.forEach((fn) => fn())
    }
  })
}

export class OfflineError extends Error {
  constructor() { super('offline'); this.offline = true }
}

const isNative = Capacitor.isNativePlatform()
const USER_AGENT = typeof navigator !== 'undefined' ? navigator.userAgent : ''

// Сколько ждём лёгкую проверку адреса. Полные запросы ждут дольше.
const PROBE_TIMEOUT = 4000
// Как часто в фоне перепроверяем, не открылся ли основной адрес снова.
const RECHECK_MS = 15 * 60 * 1000
// Лёгкая проверка на случай, если файла-пробы ещё нет на сервере.
const PROBE_PATH = '/robots.txt'
// Файл-проба: 64 КБ base64-текста (случайные байты), лежит в /var/www/apk/ и отдаётся
// всеми входами (origin, Cloudflare, шлюз). Нужен, чтобы отличить рабочий
// маршрут от «соединение есть, а данные не идут».
const PROBE_FILE = '/apk/probe.bin'

let confirmed = false
let readyPromise = null
let lastDirectCheck = 0

export function resetRoute() {
  confirmed = false
  readyPromise = null
}

function httpError(status) {
  const e = new Error(`HTTP ${status}`)
  e.status = status
  return e
}

// null — файла-пробы нет (404), надо проверить по-старому.
async function probeBigFile(base, timeout) {
  if (isNative) {
    const r = await CapacitorHttp.get({
      url: `${base}${PROBE_FILE}`,
      responseType: 'arraybuffer',
      headers: { 'Cache-Control': 'no-cache' },
      connectTimeout: timeout,
      readTimeout: timeout + 2000,
    })
    if (r.status === 404) return null
    const bytes = typeof r.data === 'string' ? Math.floor((r.data.length * 3) / 4) : r.data?.byteLength ?? 0
    return probePassed(r.status, bytes)
  }
  const ctrl = new AbortController()
  const timer = setTimeout(() => ctrl.abort(), timeout + 2000)
  try {
    const r = await fetch(`${base}${PROBE_FILE}`, { signal: ctrl.signal, cache: 'no-store' })
    if (r.status === 404) return null
    const buf = await r.arrayBuffer()
    return probePassed(r.status, buf.byteLength)
  } finally {
    clearTimeout(timer)
  }
}

// Отвечает ли адрес и идут ли по нему данные. Нативный запрос — без CORS.
export async function probeBase(base, timeout = PROBE_TIMEOUT) {
  if (!online.value) return false
  // Пустая база — dev-сборка через прокси Vite: маршрут всегда текущий.
  if (!base) return true
  try {
    const bySize = await probeBigFile(base, timeout)
    if (bySize !== null) return bySize

    if (isNative) {
      const r = await CapacitorHttp.get({
        url: `${base}${PROBE_PATH}`,
        headers: { 'Cache-Control': 'no-cache' },
        connectTimeout: timeout,
        readTimeout: timeout,
      })
      return r.status === 200
    }
    const ctrl = new AbortController()
    const timer = setTimeout(() => ctrl.abort(), timeout)
    try {
      const r = await fetch(`${base}${PROBE_PATH}`, { signal: ctrl.signal, cache: 'no-store' })
      return r.ok
    } finally {
      clearTimeout(timer)
    }
  } catch {
    return false
  }
}

// Первый успешный из остальных маршрутов (основной адрес идёт первым).
async function pickOtherRoute() {
  for (const r of routeOrdering()) {
    if (!(await probeBase(r.base))) continue
    setRouteById(r.id)
    return true
  }
  return false
}

// Пока сидим на шлюзе, изредка проверяем основной адрес: если доступ
// вернулся, лучше ходить напрямую — быстрее и без посредника.
function maybeBackToDirect() {
  if (!API_BASE || route.id === 'direct') return
  if (Date.now() - lastDirectCheck < RECHECK_MS) return
  lastDirectCheck = Date.now()
  probeBase(API_BASE).then((ok) => {
    if (ok) setRouteById('direct')
  }).catch(() => {})
}

// До первого запроса проверяем сохранённый маршрут и при необходимости
// переключаемся. Дальше в рамках сессии проверка не повторяется.
async function ensureRoute() {
  if (!API_BASE) { confirmed = true; return }
  if (confirmed) {
    maybeBackToDirect()
    return
  }
  if (!readyPromise) {
    readyPromise = (async () => {
      if (!online.value) return
      if (await probeBase(route.base)) {
        confirmed = true
        maybeBackToDirect()
        return
      }
      if (await pickOtherRoute()) confirmed = true
    })()
  }
  await readyPromise
}

async function withFailover(fn) {
  await ensureRoute()
  try {
    return await fn()
  } catch (e) {
    if (!isRouteError(e) || !online.value) throw e
    resetRoute()
    if (!(await pickOtherRoute())) throw e
    confirmed = true
    return await fn()
  }
}

// Ручная проверка из настроек: перебирает все адреса и выбирает лучший.
export async function checkConnection() {
  resetRoute()
  const results = []
  for (const r of routes) results.push({ id: r.id, base: r.base, ok: await probeBase(r.base) })
  const best = results.find((x) => x.ok)
  if (best) {
    setRouteById(best.id)
    confirmed = true
  }
  return results
}

function buildUrl(path, params) {
  const qs = params ? '?' + new URLSearchParams(params).toString() : ''
  return `${route.base}${path}${qs}`
}

export async function getJSON(path, params) {
  if (!online.value) throw new OfflineError()
  return withFailover(async () => {
    if (isNative) {
      // Нативный запрос: не нужен CORS
      const r = await CapacitorHttp.get({
        url: `${route.base}${path}`,
        params: params ? Object.fromEntries(Object.entries(params).map(([k, v]) => [k, String(v)])) : undefined,
        connectTimeout: 15000,
        readTimeout: 120000,
      })
      if (r.status !== 200) throw httpError(r.status)
      return typeof r.data === 'string' ? JSON.parse(r.data) : r.data
    }
    const r = await fetch(buildUrl(path, params))
    if (!r.ok) throw httpError(r.status)
    return r.json()
  })
}

// POST JSON. Нужен для реакций и маячков — они пишут, а не читают.
export async function postJSON(path, data) {
  if (!online.value) throw new OfflineError()
  return withFailover(async () => {
    if (isNative) {
      const r = await CapacitorHttp.post({
        url: `${route.base}${path}`,
        headers: {
          'Content-Type': 'application/json',
          // Нативный HTTP не обязан присылать браузерный UA, а по нему сервер
          // отличает людей от ботов в статистике посещений.
          ...(USER_AGENT ? { 'User-Agent': USER_AGENT } : {}),
        },
        data,
        connectTimeout: 15000,
        readTimeout: 30000,
      })
      if (r.status < 200 || r.status >= 300) throw httpError(r.status)
      if (r.data == null || r.data === '') return null
      return typeof r.data === 'string' ? JSON.parse(r.data) : r.data
    }
    const r = await fetch(buildUrl(path), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(data),
    })
    if (!r.ok) throw httpError(r.status)
    return r.json().catch(() => null)
  })
}

// Ошибка API с телом ответа: чату нужны code и retry_after,
// а не только HTTP-статус.
export class ApiError extends Error {
  constructor(status, data, message) {
    super(message || data?.error || `HTTP ${status}`)
    this.status = status
    this.data = data
    this.code = data?.code
  }
}

function parseMaybeJSON(value) {
  if (value == null || value === '') return null
  try { return JSON.parse(value) } catch { return value }
}

// Универсальный JSON-запрос: нужен чату (PATCH/DELETE, свои заголовки,
// чтение тела ошибки). failover: false — для записи, чтобы не продублировать
// сообщение при переключении маршрута после потерянного ответа.
export async function apiRequest(method, path, { params, data, headers = {}, failover = true, timeout = 60000 } = {}) {
  if (!online.value) throw new OfflineError()
  const run = async () => {
    let status
    let body
    if (isNative) {
      const r = await CapacitorHttp.request({
        method: method.toUpperCase(),
        url: `${route.base}${path}`,
        params: params ? Object.fromEntries(Object.entries(params).map(([k, v]) => [k, String(v)])) : undefined,
        headers: {
          ...(data !== undefined ? { 'Content-Type': 'application/json' } : {}),
          ...(USER_AGENT ? { 'User-Agent': USER_AGENT } : {}),
          ...headers,
        },
        data: data === undefined ? undefined : data,
        connectTimeout: 15000,
        readTimeout: timeout,
      })
      status = r.status
      body = typeof r.data === 'string' ? parseMaybeJSON(r.data) : r.data
    } else {
      const r = await fetch(buildUrl(path, params), {
        method: method.toUpperCase(),
        headers: {
          ...(data !== undefined ? { 'Content-Type': 'application/json' } : {}),
          ...headers,
        },
        body: data === undefined ? undefined : JSON.stringify(data),
      })
      status = r.status
      body = await r.json().catch(() => null)
    }
    if (status < 200 || status >= 300) throw new ApiError(status, body)
    return body
  }
  return failover ? withFailover(run) : run()
}

function base64ToBytes(b64) {
  const bin = atob(b64)
  const out = new Uint8Array(bin.length)
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i)
  return out
}

// Скачать .json.gz и распаковать
export async function getGzipJSON(path) {
  if (!online.value) throw new OfflineError()
  return withFailover(async () => {
    let bytes
    if (isNative) {
      const r = await CapacitorHttp.get({
        url: `${route.base}${path}`,
        responseType: 'arraybuffer',
        connectTimeout: 15000,
        readTimeout: 300000,
      })
      if (r.status !== 200) throw httpError(r.status)
      bytes = typeof r.data === 'string' ? base64ToBytes(r.data) : new Uint8Array(r.data)
    } else {
      const r = await fetch(buildUrl(path))
      if (!r.ok) throw httpError(r.status)
      bytes = new Uint8Array(await r.arrayBuffer())
    }
    // если по дороге уже распаковали (Content-Encoding) — это сразу JSON
    if (bytes[0] !== 0x1f || bytes[1] !== 0x8b) return JSON.parse(new TextDecoder().decode(bytes))
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))
    return new Response(stream).json()
  })
}
