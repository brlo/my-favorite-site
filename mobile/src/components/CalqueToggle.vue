<script setup>
// Переключатель традиционной лексики jp-box 「正教」: калька B
// и церковные названия книг (как кнопка calque-toggle на сайте).
import { settings } from '../lib/settings.js'
</script>

<template>
  <div class="chapter-tools">
    <button
      class="btn small calque-toggle"
      :class="{ pressed: settings.jpBoxOrthodox }"
      :aria-pressed="settings.jpBoxOrthodox"
      :title="settings.jpBoxOrthodox
        ? '正教会の伝統的な用語で表示中。押すと一般的な用語に戻ります。'
        : '一般的な用語で表示中。押すと正教会の伝統的な用語に切り替えます。'"
      lang="ja"
      @click="settings.jpBoxOrthodox = !settings.jpBoxOrthodox"
    >正教</button>
  </div>
</template>
