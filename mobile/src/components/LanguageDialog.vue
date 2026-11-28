<script setup>
// Первый запуск: выбор языка интерфейса до рендера основных экранов.
import { ref } from 'vue'
import { t, uiLang, LOCALES, LOCALE_NAMES } from '../lib/i18n.js'

const emit = defineEmits(['choose'])
const selected = ref(uiLang.value)

function choose() {
  emit('choose', selected.value)
}
</script>

<template>
  <div class="lang-overlay" role="dialog" aria-modal="true" :aria-label="t('choose_language')">
    <div class="lang-dialog">
      <h1 class="lang-title">{{ t('choose_language') }}</h1>
      <p class="lang-hint">{{ t('choose_language_hint') }}</p>

      <div class="lang-grid" role="listbox" :aria-label="t('ui_lang')">
        <button
          v-for="code in LOCALES"
          :key="code"
          type="button"
          class="lang-choice"
          :class="{ active: selected === code }"
          role="option"
          :aria-selected="selected === code"
          :lang="code"
          dir="auto"
          @click="selected = code"
        >
          {{ LOCALE_NAMES[code] }}
        </button>
      </div>

      <button type="button" class="btn lang-continue" @click="choose">{{ t('continue') }}</button>
    </div>
  </div>
</template>
