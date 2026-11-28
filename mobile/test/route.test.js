import { test } from 'node:test'
import assert from 'node:assert/strict'
import { routeOrder, isTransportError, isRouteError, mapAbsoluteUrl, probePassed, PROBE_MIN_BYTES } from '../src/lib/route-core.js'

const ROUTES = [
  { id: 'direct', base: 'https://bibleox.com', res: null },
  { id: 'in', base: 'https://in.bibleox.com:8443', res: '/__res' },
]

test('routeOrder: основной адрес первым, текущий пропускается', () => {
  assert.deepEqual(routeOrder(ROUTES, 'direct').map((r) => r.id), ['in'])
  assert.deepEqual(routeOrder(ROUTES, 'in').map((r) => r.id), ['direct'])
})

test('isTransportError: ответ сервера — не транспортная ошибка', () => {
  assert.equal(isTransportError(new TypeError('failed to fetch')), true)
  assert.equal(isTransportError(new Error('timeout')), true)
  assert.equal(isTransportError(null), true)
  const e = new Error('HTTP 500')
  e.status = 500
  assert.equal(isTransportError(e), false)
})

test('isRouteError: 5xx шлюза тоже повод сменить маршрут', () => {
  const err = (status) => Object.assign(new Error(`HTTP ${status}`), { status })
  assert.equal(isRouteError(err(502)), true)
  assert.equal(isRouteError(err(503)), true)
  assert.equal(isRouteError(err(504)), true)
  assert.equal(isRouteError(err(404)), false)
  assert.equal(isRouteError(err(422)), false)
})

test('mapAbsoluteUrl: напрямую адреса не меняются', () => {
  const opts = { base: 'https://bibleox.com', res: null, siteHost: 'bibleox.com', resHost: 'res.bibleox.com' }
  assert.equal(mapAbsoluteUrl('https://res.bibleox.com/s/audio/a.mp3', opts), 'https://res.bibleox.com/s/audio/a.mp3')
})

test('mapAbsoluteUrl: через шлюз статика уходит на /__res', () => {
  const opts = { base: 'https://in.bibleox.com:8443', res: '/__res', siteHost: 'bibleox.com', resHost: 'res.bibleox.com' }
  assert.equal(
    mapAbsoluteUrl('https://res.bibleox.com/s/audio/bib/ru/gen/gen1.mp3', opts),
    'https://in.bibleox.com:8443/__res/s/audio/bib/ru/gen/gen1.mp3'
  )
  assert.equal(
    mapAbsoluteUrl('https://bibleox.com/img/cover.png?v=2', opts),
    'https://in.bibleox.com:8443/img/cover.png?v=2'
  )
  assert.equal(
    mapAbsoluteUrl('https://www.bibleox.com/ru/', opts),
    'https://in.bibleox.com:8443/ru/'
  )
})

test('mapAbsoluteUrl: чужие ссылки не трогаем', () => {
  const opts = { base: 'https://in.bibleox.com:8443', res: '/__res', siteHost: 'bibleox.com', resHost: 'res.bibleox.com' }
  assert.equal(mapAbsoluteUrl('https://example.com/a', opts), 'https://example.com/a')
  assert.equal(mapAbsoluteUrl('not a url', opts), 'not a url')
  assert.equal(mapAbsoluteUrl('/relative/path', opts), '/relative/path')
})

test('probePassed: нужен файл-проба целиком', () => {
  assert.equal(probePassed(200, PROBE_MIN_BYTES), true)
  assert.equal(probePassed(200, PROBE_MIN_BYTES - 1), false)
  assert.equal(probePassed(200, 19139), false) // обрыв на 19 КБ, как режут CF
  assert.equal(probePassed(404, 65536), false)
  assert.equal(probePassed(200, '65536'), true)
})
