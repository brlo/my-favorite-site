// Сравнение версий вида "0.2.4" / "1.0" — без зависимостей, чтобы тестировать.

export function parseVersion(v) {
  return String(v ?? '')
    .split(/[.\-+]/)
    .map((x) => parseInt(x, 10))
    .map((n) => (Number.isFinite(n) ? n : 0))
}

// true, если remote новее local
export function isNewer(remote, local) {
  const a = parseVersion(remote)
  const b = parseVersion(local)
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const x = a[i] ?? 0
    const y = b[i] ?? 0
    if (x !== y) return x > y
  }
  return false
}
