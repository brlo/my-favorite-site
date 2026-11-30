<script setup>
// Плашка синтеза речи: видна, пока читаем статью или главу вслух.
import { t } from '../lib/i18n.js'
import { tts, stopTts } from '../lib/tts.js'
</script>

<template>
  <div v-if="tts.active" class="tts-bar">
    <button type="button" class="icon-btn" :aria-label="t('stop')" @click="stopTts">
      <svg viewBox="0 0 24 24"><rect x="6" y="6" width="12" height="12" rx="1.5"></rect></svg>
    </button>
    <div class="tts-info">
      <div class="tts-title">{{ tts.title }}</div>
      <div class="tts-sub">{{ t('read_aloud') }}</div>
    </div>
  </div>
</template>
