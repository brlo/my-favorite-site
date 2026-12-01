<script setup>
// Нижняя шторка с действиями: «В заметку», «Копировать» и т.п.
// Её можно закрыть тапом по фону, кнопкой «назад» или потянув за верхнюю
// часть вниз. Верхний слот нужен чату для выбора реакции.
import { ref, onMounted, onUnmounted } from 'vue'
import { App as CapApp } from '@capacitor/app'
import { t } from '../lib/i18n.js'
import { enterOverlay, leaveOverlay } from '../lib/overlay.js'

defineProps({
  preview: { type: String, default: '' },
  actions: { type: Array, default: () => [] },
})
const emit = defineEmits(['action', 'close'])

const sheetEl = ref(null)
const overlayEl = ref(null)
let backHandle = null
let dragging = false
let dismissing = false
let startY = 0
let delta = 0
let startedAt = 0

onMounted(() => {
  enterOverlay()
  backHandle = CapApp.addListener('backButton', () => dismiss())
})

onUnmounted(() => {
  leaveOverlay()
  backHandle?.then((handle) => handle.remove()).catch(() => {})
})

function run(action) {
  emit('action', action.key)
  emit('close')
}

function onDown(event) {
  if (event.pointerType === 'mouse' && event.button !== 0) return
  dragging = true
  dismissing = false
  startY = event.clientY
  delta = 0
  startedAt = Date.now()
  sheetEl.value?.classList.add('dragging')
  event.currentTarget.setPointerCapture?.(event.pointerId)
}

function onMove(event) {
  if (!dragging) return
  delta = Math.max(0, event.clientY - startY)
  if (delta > 0) event.preventDefault?.()
  const sheet = sheetEl.value
  if (sheet) sheet.style.transform = `translateY(${delta}px)`
  if (overlayEl.value) overlayEl.value.style.opacity = String(Math.max(0.2, 1 - delta / 320))
}

function onUp(event) {
  if (!dragging) return
  dragging = false
  event.currentTarget.releasePointerCapture?.(event.pointerId)
  const quick = Date.now() - startedAt < 260
  if (delta > 120 || (quick && delta > 36)) {
    dismiss()
  } else {
    resetDrag()
  }
}

function resetDrag() {
  dragging = false
  const sheet = sheetEl.value
  if (sheet) {
    sheet.classList.remove('dragging')
    sheet.style.transform = ''
  }
  if (overlayEl.value) overlayEl.value.style.opacity = ''
}

function dismiss() {
  if (dismissing) return
  dismissing = true
  dragging = false
  if (sheetEl.value) {
    sheetEl.value.classList.remove('dragging')
    sheetEl.value.style.transform = 'translateY(100%)'
  }
  if (overlayEl.value) overlayEl.value.style.opacity = '0'
  setTimeout(() => emit('close'), 170)
}
</script>

<template>
  <div ref="overlayEl" class="sheet-overlay" @click.self="dismiss">
    <div ref="sheetEl" class="sheet" role="dialog" aria-modal="true">
      <div
        class="sheet-grab"
        @pointerdown="onDown"
        @pointermove="onMove"
        @pointerup="onUp"
        @pointercancel="onUp"
      >
        <div class="sheet-handle" aria-hidden="true"></div>
      </div>
      <slot name="top"></slot>
      <p
        v-if="preview"
        class="sheet-preview"
        @pointerdown="onDown"
        @pointermove="onMove"
        @pointerup="onUp"
        @pointercancel="onUp"
      >{{ preview }}</p>
      <slot name="actions">
        <button
          v-for="action in actions"
          :key="action.key"
          type="button"
          class="sheet-action"
          :class="{ primary: action.primary }"
          @click="run(action)"
        >
          <svg v-if="action.icon" class="sheet-icon" viewBox="0 0 24 24" aria-hidden="true">
            <path :d="action.icon"></path>
          </svg>
          <span>{{ action.label }}</span>
        </button>
      </slot>
      <button type="button" class="sheet-action sheet-cancel" @click="dismiss">{{ t('cancel') }}</button>
    </div>
  </div>
</template>
