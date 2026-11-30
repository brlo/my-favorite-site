// Короткое сообщение внизу экрана: «Добавлено в заметку», «Скопировано».
import { reactive } from 'vue'

export const toast = reactive({ message: '' })

let timer = null

export function showToast(message, ms = 2600) {
  toast.message = String(message || '')
  clearTimeout(timer)
  if (!toast.message) return
  timer = setTimeout(() => { toast.message = '' }, ms)
}
