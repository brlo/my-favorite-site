<script setup>
// Список заметок: черновики, которые собираются во время чтения.
import { ref, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { t, uiLang } from '../lib/i18n.js'
import { listNotes, createNote, noteSnippet } from '../lib/notes.js'

const router = useRouter()
const notes = ref([])
const loading = ref(true)

function noteTitle(note) {
  return (note.title || '').trim() || t('untitled_note')
}

function formatDate(ts) {
  try {
    return new Date(ts).toLocaleDateString(uiLang.value, { day: 'numeric', month: 'short' })
  } catch {
    return new Date(ts).toLocaleDateString()
  }
}

async function load() {
  try {
    notes.value = await listNotes()
  } finally {
    loading.value = false
  }
}

onMounted(load)

function open(note) {
  router.push({ name: 'note', params: { id: String(note.id) } })
}

async function add() {
  const note = await createNote()
  router.push({ name: 'note', params: { id: String(note.id) } })
}
</script>

<template>
  <div class="page-pad notes-view">
    <header class="top-bar">
      <h1>{{ t('notes') }}</h1>
      <button type="button" class="btn small" @click="add">{{ t('new_note') }}</button>
    </header>

    <div v-if="loading" class="spinner"></div>
    <p v-else-if="!notes.length" class="note">{{ t('notes_empty') }}</p>

    <ul v-else class="notes-list">
      <li v-for="note in notes" :key="note.id">
        <button type="button" class="note-item" @click="open(note)">
          <span class="note-item-head">
            <span class="note-item-title">{{ noteTitle(note) }}</span>
            <span class="note-item-date">{{ formatDate(note.updated_at) }}</span>
          </span>
          <span v-if="noteSnippet(note)" class="note-item-snippet">{{ noteSnippet(note) }}</span>
        </button>
      </li>
    </ul>
  </div>
</template>
