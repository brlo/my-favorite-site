// Открытые модальные списки. Системная кнопка «назад» на Android должна
// закрывать их, а не уводить с экрана (см. обработчик в App.vue).
import { ref } from 'vue'

const count = ref(0)

export function isOverlayOpen() {
  return count.value > 0
}

export function enterOverlay() {
  count.value += 1
}

export function leaveOverlay() {
  count.value = Math.max(0, count.value - 1)
}
