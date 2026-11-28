// Чистая логика выбора маршрута до сервера: без Vue и Capacitor,
// чтобы её можно было прогнать обычными тестами (test/route.test.js).

// Порядок перебора: сначала основной адрес, потом шлюзы.
// Текущий маршрут пропускаем — про него уже известно, что он не отвечает.
export function routeOrder(routes, currentId) {
  return routes.filter((r) => r.id !== currentId)
}

// Транспортная ошибка: ответа не было вовсе (таймаут, обрыв, DNS).
export function isTransportError(e) {
  return !(e && typeof e.status === 'number')
}

// Маршрут не годится: либо нет ответа, либо шлюз не смог достучаться до origin.
export function isRouteError(e) {
  return isTransportError(e) || e.status === 502 || e.status === 503 || e.status === 504
}

// Абсолютные адреса из контента (bibleox.com, res.bibleox.com) переводим
// на адрес шлюза: в заблокированной сети они иначе не откроются.
export function mapAbsoluteUrl(url, { base, res, siteHost, resHost }) {
  if (!res) return url
  let u
  try {
    u = new URL(url)
  } catch {
    return url
  }
  if (u.protocol !== 'http:' && u.protocol !== 'https:') return url
  if (u.hostname === resHost) return `${base}${res}${u.pathname}${u.search}`
  if (u.hostname === siteHost || u.hostname === `www.${siteHost}`) return `${base}${u.pathname}${u.search}`
  return url
}
