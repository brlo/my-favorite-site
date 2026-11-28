<script setup>
// Показать/скрыть фуригану — как кнопка furigana-toggle в text-bar на сайте.
// Иконка: 山 с подписью やま, когда фуригана включена, и просто 山, когда скрыта.
import { settings } from '../lib/settings.js'
</script>

<template>
  <button
    class="btn small furigana-toggle"
    :class="{ off: settings.furiganaOff }"
    :aria-pressed="!settings.furiganaOff"
    title="ふりがな"
    aria-label="ふりがな"
    lang="ja"
    @click="settings.furiganaOff = !settings.furiganaOff"
  >
    <svg v-if="!settings.furiganaOff" width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
      <text x="9" y="5.6" text-anchor="middle" font-size="4.6" fill="currentColor">やま</text>
      <text x="9" y="15" text-anchor="middle" font-size="10.5" fill="currentColor">山</text>
    </svg>
    <svg v-else width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
      <text x="9" y="14.6" text-anchor="middle" font-size="12" fill="currentColor">山</text>
    </svg>
  </button>
</template>
