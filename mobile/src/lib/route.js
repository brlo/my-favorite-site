// Маршрут до сервера: напрямую или через шлюз.
//
// В странах, где bibleox.com блокируют, приложение пробует резервный адрес
// из GATEWAYS. Шлюз отдаёт тот же контент по тем же путям API, а статику
// res.bibleox.com — под префиксом /__res. Выбранный маршрут запоминается,
// чтобы не тратить время на проверки при каждом запуске.
import { reactive, computed } from 'vue'
import { API_BASE, GATEWAYS } from './config.js'
import { mapAbsoluteUrl } from './route-core.js'

const STORE_KEY = 'net_route'
const RES_HOST = 'res.bibleox.com'

function hostOf(url) {
  try {
    return new URL(url).hostname
  } catch {
    return 'bibleox.com'
  }
}

const SITE_HOST = hostOf(API_BASE)

export const routes = [
  { id: 'direct', base: API_BASE, res: null },
  ...GATEWAYS.map((g) => ({ id: g.id, base: g.base, res: g.res ?? '/__res' })),
]

export const route = reactive({ id: 'direct', base: API_BASE, res: null })

export const viaGateway = computed(() => route.id !== 'direct')

export function setRouteById(id) {
  const found = routes.find((r) => r.id === id)
  if (!found) return false
  route.id = found.id
  route.base = found.base
  route.res = found.res
  try {
    localStorage.setItem(STORE_KEY, found.id)
  } catch {}
  return true
}

export function loadRoute() {
  try {
    const saved = localStorage.getItem(STORE_KEY)
    if (saved) setRouteById(saved)
  } catch {}
}

// Адрес файла на сервере ресурсов с учётом маршрута:
// напрямую — res.bibleox.com, через шлюз — <шлюз>/__res.
export function resBase(fallback) {
  return route.res ? `${route.base}${route.res}` : fallback || API_BASE
}

export function mapUrl(url) {
  return mapAbsoluteUrl(url, {
    base: route.base,
    res: route.res,
    siteHost: SITE_HOST,
    resHost: RES_HOST,
  })
}

export function routeOrdering() {
  return routes.filter((r) => r.id !== route.id)
}
