// Открытые модальные списки. Системная кнопка «назад» на Android должна
// закрывать их, а не уводить с экрана (см. обработчик в App.vue).
import { ref } from 'vue'

const count = ref(0)
// Режим выделения стихов — не модалка, но «назад» должен сначала выйти из него
const selectionMode = ref(false)

export function isOverlayOpen() {
  return count.value > 0
}

export function enterOverlay() {
  count.value += 1
}

export function leaveOverlay() {
  count.value = Math.max(0, count.value - 1)
}

export function setSelectionMode(on) {
  selectionMode.value = !!on
}

export function isSelectionMode() {
  return selectionMode.value
}
