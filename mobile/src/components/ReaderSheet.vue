<script setup>
// Настройки чтения: шрифт, палитра, яркость, качельки громкости.
// Открывается сам в первый раз и по кнопке «Aa» в шапке.
import { computed, onMounted, onUnmounted } from 'vue'
import { App as CapApp } from '@capacitor/app'
import { t } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { enterOverlay, leaveOverlay } from '../lib/overlay.js'

const emit = defineEmits(['close'])

const brightness = computed({
  get: () => Math.round((settings.brightness ?? 1) * 100),
  set: (value) => { settings.brightness = Number(value) / 100 },
})

const palettes = computed(() => [
  { key: 'light', label: t('theme_light') },
  { key: 'sepia', label: t('theme_sepia') },
  { key: 'dark', label: t('theme_dark') },
  { key: 'black', label: t('theme_black') },
])

let backHandle = null

onMounted(() => {
  enterOverlay()
  backHandle = CapApp.addListener('backButton', () => emit('close'))
})

onUnmounted(() => {
  leaveOverlay()
  backHandle?.then((handle) => handle.remove()).catch(() => {})
})
</script>

<template>
  <div class="sheet-overlay" @click.self="emit('close')">
    <div class="sheet reader-sheet" role="dialog" aria-modal="true">
      <div class="sheet-handle" aria-hidden="true"></div>
      <h2 class="reader-title">{{ t('reader_settings') }}</h2>

      <label class="reader-row">
        <span>{{ t('font_size') }}: {{ settings.fontSize }}</span>
        <input v-model.number="settings.fontSize" type="range" min="14" max="30" step="1" />
      </label>
      <p class="font-preview" :style="{ fontSize: `${settings.fontSize}px` }" dir="auto">{{ t('font_sample') }}</p>

      <div class="reader-row">
        <span>{{ t('theme') }}</span>
        <div class="reader-palettes">
          <button
            v-for="palette in palettes"
            :key="palette.key"
            type="button"
            :class="{ active: settings.theme === palette.key }"
            @click="settings.theme = palette.key"
          >{{ palette.label }}</button>
        </div>
      </div>

      <label class="reader-row">
        <span>{{ t('brightness') }}: {{ brightness }}%</span>
        <input v-model.number="brightness" type="range" min="20" max="100" step="1" />
      </label>

      <label class="reader-check">
        <input v-model="settings.volumePaging" type="checkbox" />
        <span>{{ t('volume_paging') }}</span>
      </label>

      <button type="button" class="sheet-action primary" @click="emit('close')">{{ t('continue') }}</button>
    </div>
  </div>
</template>
