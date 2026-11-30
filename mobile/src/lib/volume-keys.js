// Качельки громкости в режиме чтения: нативный MainActivity перехватывает
// кнопки, только когда JS включает этот режим, и зовёт window.__onVolumeKey.
// Пока играет аудио, режим выключен — громкость регулируется системой.

export function setVolumePaging(enabled) {
  try {
    window.AndroidReader?.setVolumePaging(!!enabled)
  } catch {}
}

// Возвращает функцию отписки. Направление: -1 вверх, +1 вниз.
export function listenVolumeKeys(handler) {
  window.__onVolumeKey = handler
  return () => {
    if (window.__onVolumeKey === handler) delete window.__onVolumeKey
  }
}

export function scrollByScreen(direction) {
  const root = document.documentElement
  const safeTop = parseFloat(getComputedStyle(root).getPropertyValue('--safe-top')) || 0
  const fontSize = parseFloat(getComputedStyle(root).getPropertyValue('--text-size')) || 18
  // Перекрываем одну строку: при крупном шрифте иначе последняя строка
  // экрана оказывается уже за пределами нового вида.
  const line = fontSize * 1.8

  // Нижнюю границу читаемой области задаёт самая верхняя из нижних панелей:
  // навигация, выбор стихов, синтез или плеер.
  const bars = ['.bottom-nav', '.select-bar', '.tts-bar', '.audio-bar']
    .map((selector) => document.querySelector(selector))
    .filter(Boolean)
  const bottom = bars.length
    ? Math.min(...bars.map((el) => el.getBoundingClientRect().top))
    : window.innerHeight

  const visible = Math.max(200, bottom - safeTop)
  const step = Math.max(200, visible - line)
  window.scrollBy({ top: direction * step, behavior: 'auto' })
}
