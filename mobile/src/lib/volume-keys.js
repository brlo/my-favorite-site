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
  const step = Math.max(240, window.innerHeight - 120)
  window.scrollBy({ top: direction * step, behavior: 'smooth' })
}
