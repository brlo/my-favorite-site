<script setup>
// Выбор языка интерфейса: первый запуск (с кнопкой «Продолжить») или
// экран из настроек (выбор применяется сразу, есть закрытие).
import { ref, computed } from 'vue'
import { t, uiLang, LOCALES, LOCALE_NAMES } from '../lib/i18n.js'
import PickerDialog from './PickerDialog.vue'

const props = defineProps({
  // 'first-run' — выбор ещё не сохранён; 'settings' — смена языка в настройках
  mode: { type: String, default: 'first-run' },
})
const emit = defineEmits(['choose', 'close'])

const isSettings = computed(() => props.mode === 'settings')
const selected = ref(uiLang.value)

const title = computed(() => (isSettings.value ? t('ui_lang') : t('choose_language')))
const hint = computed(() => (isSettings.value ? '' : t('choose_language_hint')))

function pick(code) {
  selected.value = code
  if (isSettings.value) emit('choose', code)
}

function choose() {
  emit('choose', selected.value)
}
</script>

<template>
  <PickerDialog
    :title="title"
    :hint="hint"
    :dismissible="isSettings"
    @close="emit('close')"
  >
    <li v-for="code in LOCALES" :key="code">
      <button
        type="button"
        class="picker-choice"
        :class="{ active: selected === code }"
        :aria-pressed="selected === code"
        :lang="code"
        dir="auto"
        @click="pick(code)"
      >
        <span class="picker-item-body">
          <span class="picker-name">{{ LOCALE_NAMES[code] }}</span>
        </span>
        <span class="picker-check" aria-hidden="true">{{ selected === code ? '✓' : '' }}</span>
      </button>
    </li>

    <template #footer>
      <button v-if="!isSettings" type="button" class="btn picker-continue" @click="choose">
        {{ t('continue') }}
      </button>
    </template>
  </PickerDialog>
</template>
