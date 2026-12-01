<script setup>
import { computed, onMounted, onUnmounted, watch } from 'vue'
import { useRoute } from 'vue-router'
import { t } from '../lib/i18n.js'
import { settings } from '../lib/settings.js'
import { online } from '../lib/net.js'
import { chatState, refreshUnread } from '../lib/chat.js'

const route = useRoute()
const section = computed(() => {
  const n = route.name
  if (n === 'bible' || n === 'chapter') return 'bible'
  if (n === 'page' || n === 'news' || n === 'tag') return 'page'
  if (n === 'notes' || n === 'note') return 'notes'
  return n
})

const bibleLink = computed(() => {
  const r = settings.lastRead
  return r ? `/bible/${r.tr}/${r.book}/${r.chapter}` : '/bible'
})
const pagesLink = computed(() => {
  const p = settings.lastPage
  return section.value === 'page' || !p ? `/w/${settings.pagesLang}` : `/w/${p.lang}/${encodeURIComponent(p.path)}`
})

const chatBadge = computed(() => {
  const count = Number(chatState.unread.count) || 0
  return count > 99 ? '99+' : String(count)
})

let timer = null
onMounted(() => {
  // Счётчик чата обновляется редко: только пока приложение на переднем плане.
  refreshUnread()
  timer = setInterval(() => {
    if (document.visibilityState === 'visible') refreshUnread()
  }, 60000)
})
onUnmounted(() => clearInterval(timer))
watch(online, (value) => { if (value) refreshUnread() })
</script>

<template>
  <nav class="bottom-nav">
    <router-link :to="section === 'bible' ? '/bible' : bibleLink" :class="{ active: section === 'bible' }">
      <svg viewBox="0 0 24 24"><path d="M12 6.04A8.97 8.97 0 0 0 6 3.75c-1.05 0-2.06.18-3 .51v14.25A8.99 8.99 0 0 1 6 18c2.3 0 4.4.87 6 2.29m0-14.25a8.97 8.97 0 0 1 6-2.29c1.05 0 2.06.18 3 .51v14.25A8.99 8.99 0 0 0 18 18a8.97 8.97 0 0 0-6 2.29m0-14.25v14.25"/></svg>
      <span>{{ t('bible') }}</span>
    </router-link>
    <router-link :to="pagesLink" :class="{ active: section === 'page' }">
      <svg viewBox="0 0 24 24"><path d="M3.75 6.75h16.5M3.75 12h16.5m-16.5 5.25h16.5"/></svg>
      <span>{{ t('materials') }}</span>
    </router-link>
    <router-link to="/notes" :class="{ active: section === 'notes' }">
      <svg viewBox="0 0 24 24"><path d="M4 20h4l10-10a2.8 2.8 0 0 0-4-4L4 16v4Z"></path><path d="m13.5 6.5 4 4"></path></svg>
      <span>{{ t('notes') }}</span>
    </router-link>
    <router-link to="/chat" :class="{ active: section === 'chat' }">
      <span class="nav-icon">
        <svg viewBox="0 0 24 24"><path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/></svg>
        <span v-if="Number(chatState.unread.count) > 0" class="nav-badge">{{ chatBadge }}</span>
      </span>
      <span>{{ t('chat') }}</span>
    </router-link>
    <router-link to="/search" :class="{ active: section === 'search' }">
      <svg viewBox="0 0 24 24"><path d="m21 21-5.2-5.2m0 0A7.5 7.5 0 1 0 5.2 5.2a7.5 7.5 0 0 0 10.6 10.6Z"/></svg>
      <span>{{ t('search') }}</span>
    </router-link>
    <router-link to="/settings" :class="{ active: section === 'settings' }">
      <svg viewBox="0 0 24 24"><path d="M10.5 6h9.75M10.5 6a1.5 1.5 0 1 1-3 0m3 0a1.5 1.5 0 1 0-3 0M3.75 6H7.5m3 12h9.75m-9.75 0a1.5 1.5 0 0 1-3 0m3 0a1.5 1.5 0 0 0-3 0m-3.75 0H7.5m9-6h3.75m-3.75 0a1.5 1.5 0 0 1-3 0m3 0a1.5 1.5 0 0 0-3 0m-9.75 0h9.75"/></svg>
      <span>{{ t('settings') }}</span>
    </router-link>
  </nav>
</template>
