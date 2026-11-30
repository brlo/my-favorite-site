<script setup>
// Нижняя шторка с действиями: «В заметку», «Копировать».
// Android-кнопка «назад» закрывает шторку, а не уводит с экрана.
import { onMounted, onUnmounted } from 'vue'
import { App as CapApp } from '@capacitor/app'
import { t } from '../lib/i18n.js'
import { enterOverlay, leaveOverlay } from '../lib/overlay.js'

defineProps({
  preview: { type: String, default: '' },
  actions: { type: Array, default: () => [] },
})
const emit = defineEmits(['action', 'close'])

let backHandle = null

onMounted(() => {
  enterOverlay()
  backHandle = CapApp.addListener('backButton', () => emit('close'))
})

onUnmounted(() => {
  leaveOverlay()
  backHandle?.then((handle) => handle.remove()).catch(() => {})
})

function run(action) {
  emit('action', action.key)
  emit('close')
}
</script>

<template>
  <div class="sheet-overlay" @click.self="emit('close')">
    <div class="sheet" role="dialog" aria-modal="true">
      <div class="sheet-handle" aria-hidden="true"></div>
      <p v-if="preview" class="sheet-preview">{{ preview }}</p>
      <button
        v-for="action in actions"
        :key="action.key"
        type="button"
        class="sheet-action"
        :class="{ primary: action.primary }"
        @click="run(action)"
      >{{ action.label }}</button>
      <button type="button" class="sheet-action sheet-cancel" @click="emit('close')">{{ t('cancel') }}</button>
    </div>
  </div>
</template>
