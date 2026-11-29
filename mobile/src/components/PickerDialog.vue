<script setup>
// Общая оболочка выбора из списка: язык интерфейса, перевод Библии.
// Список — слот, у каждого пункта свой обработчик; здесь только рамка,
// кнопка закрытия и прокрутка к текущему пункту.
import { ref, onMounted, onUnmounted } from 'vue'
import { App as CapApp } from '@capacitor/app'
import { t } from '../lib/i18n.js'
import { enterOverlay, leaveOverlay } from '../lib/overlay.js'

const props = defineProps({
  title: { type: String, required: true },
  hint: { type: String, default: '' },
  dismissible: { type: Boolean, default: false },
})
const emit = defineEmits(['close'])

const listEl = ref(null)
let backHandle = null

// Текущий пункт может быть в середине списка — показываем его сразу.
// Строку над ним выравниваем по границе, но сам пункт не обрезаем.
onMounted(() => {
  enterOverlay()
  // На Android «назад» закрывает список; в первом запуске выбора ещё нет,
  // поэтому диалог не закрываем.
  backHandle = CapApp.addListener('backButton', () => {
    if (props.dismissible) emit('close')
  })

  const list = listEl.value
  const active = list?.querySelector('.picker-choice.active')
  if (!list || !active) return
  const row = active.offsetHeight
  const max = list.scrollHeight - list.clientHeight
  const need = active.offsetTop + row - list.clientHeight
  const target = Math.min(Math.max(active.offsetTop - row, 0), max)
  list.scrollTop = Math.min(max, Math.max(Math.floor(target / row) * row, need))
})

onUnmounted(() => {
  leaveOverlay()
  backHandle?.then((handle) => handle.remove()).catch(() => {})
})
</script>

<template>
  <div
    class="picker-overlay"
    role="dialog"
    aria-modal="true"
    aria-labelledby="picker-title"
    @click.self="dismissible && emit('close')"
  >
    <div class="picker-dialog" :class="{ 'no-hint': !hint }">
      <header class="picker-head">
        <h1 id="picker-title" class="picker-title">{{ title }}</h1>
        <button
          v-if="dismissible"
          type="button"
          class="picker-close"
          :aria-label="t('cancel')"
          @click="emit('close')"
        >×</button>
      </header>
      <p v-if="hint" class="picker-hint">{{ hint }}</p>

      <ul ref="listEl" class="picker-list">
        <slot />
      </ul>

      <slot name="footer" />
    </div>
  </div>
</template>
