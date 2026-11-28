import { test } from 'node:test'
import assert from 'node:assert/strict'
import { isNewer, parseVersion } from '../src/lib/version.js'

test('parseVersion: числовые части', () => {
  assert.deepEqual(parseVersion('0.2.4'), [0, 2, 4])
  assert.deepEqual(parseVersion('1.0'), [1, 0])
  assert.deepEqual(parseVersion('%s'), [0])
  assert.deepEqual(parseVersion(null), [0])
})

test('isNewer: обычное сравнение', () => {
  assert.equal(isNewer('0.2.4', '0.2.3'), true)
  assert.equal(isNewer('0.2.3', '0.2.4'), false)
  assert.equal(isNewer('0.2.3', '0.2.3'), false)
})

test('isNewer: числа сравниваются как числа, не как строки', () => {
  assert.equal(isNewer('0.2.10', '0.2.9'), true)
  assert.equal(isNewer('0.10.0', '0.9.9'), true)
  assert.equal(isNewer('1.0', '0.9.9'), true)
})

test('isNewer: разная длина и суффиксы', () => {
  assert.equal(isNewer('1.0', '1.0.0'), false)
  assert.equal(isNewer('1.0.1', '1.0'), true)
  assert.equal(isNewer('0.2.4-beta', '0.2.4'), false)
  assert.equal(isNewer('', '0.2.3'), false)
  assert.equal(isNewer('0.0.1', ''), true)
})
