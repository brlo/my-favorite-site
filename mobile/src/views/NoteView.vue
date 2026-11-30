<script setup>
// Редактор заметки: автосохранение, счётчик символов, копирование целиком.
import { ref, computed, watch, onMounted, onUnmounted, nextTick } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { t } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { getNote, saveNote, deleteNote } from '../lib/notes.js'
import { copyText } from '../lib/clipboard.js'
import { showToast } from '../lib/toast.js'

const route = useRoute()
const router = useRouter()

const note = ref(null)
const title = ref('')
const body = ref('')
const loading = ref(true)
const notFound = ref(false)
const area = ref(null)

let saveTimer = null
let dirty = false
let loaded = false

const count = computed(() => body.value.length)

async function load() {
  const row = await getNote(route.params.id)
  if (!row) {
    notFound.value = true
    loading.value = false
    return
  }
  note.value = row
  title.value = row.title || ''
  body.value = row.body || ''
  settings.activeNoteId = row.id
  loaded = true
  loading.value = false
  if (!body.value) nextTick(() => area.value?.focus())
}

// Пишем не на каждую букву, а через паузу; при уходе с экрана и сворачивании — сразу.
function scheduleSave() {
  if (!loaded) return
  dirty = true
  clearTimeout(saveTimer)
  saveTimer = setTimeout(save, 350)
}

async function save() {
  clearTimeout(saveTimer)
  saveTimer = null
  if (!note.value || !dirty) return
  dirty = false
  await saveNote(note.value.id, { title: title.value, body: body.value })
}

watch([title, body], scheduleSave)

function onVisibility() {
  if (document.hidden) save()
}

onMounted(() => {
  load()
  document.addEventListener('visibilitychange', onVisibility)
})

onUnmounted(() => {
  document.removeEventListener('visibilitychange', onVisibility)
  save()
})

async function copyAll() {
  await save()
  if (!body.value.trim()) return
  const ok = await copyText(body.value)
  showToast(ok ? t('copied') : t('error'))
}

async function remove() {
  if (!confirm(t('confirm_delete'))) return
  await save()
  const id = note.value?.id
  note.value = null
  await deleteNote(id)
  router.replace({ name: 'notes' })
}
</script>

<template>
  <div class="page-pad note-view">
    <header class="top-bar note-head">
      <button type="button" class="icon-btn" :aria-label="t('back')" @click="router.back()">←</button>
      <h1>{{ t('notes') }}</h1>
      <button
        type="button"
        class="icon-btn"
        :disabled="!body.trim()"
        :aria-label="t('copy')"
        @click="copyAll"
      >
        <svg viewBox="0 0 24 24"><rect x="9" y="9" width="11" height="11" rx="2"></rect><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"></path></svg>
      </button>
      <button type="button" class="icon-btn danger" :aria-label="t('delete')" @click="remove">
        <svg viewBox="0 0 24 24"><path d="M4 7h16M10 11v6M14 11v6M5 7l1 13h12l1-13M9 7V4h6v3"></path></svg>
      </button>
    </header>

    <div v-if="loading" class="spinner"></div>
    <p v-else-if="notFound" class="note">{{ t('page_not_found') }}</p>

    <template v-else>
      <input v-model="title" class="note-title" :placeholder="t('note_title_placeholder')" dir="auto" />
      <textarea
        ref="area"
        v-model="body"
        class="note-body"
        :placeholder="t('note_placeholder')"
        :style="{ fontSize: 'var(--text-size)' }"
        dir="auto"
      ></textarea>
      <div class="note-meta">{{ count }} {{ t('characters') }}</div>
    </template>
  </div>
</template>
