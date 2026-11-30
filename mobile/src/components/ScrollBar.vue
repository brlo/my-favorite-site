<script setup>
// Быстрый бегунок сбоку длинных статей и глав: тянется пальцем,
// показывает текущий раздел. Обычная прокрутка продолжает работать.
import { ref, onMounted, onUnmounted } from 'vue'

const track = ref(null)
const label = ref('')
const thumbTop = ref(0)
const thumbHeight = ref(40)
const active = ref(false)
const visible = ref(false)

let raf = 0
let observer = null
let drag = null
let labelTimer = null

const clamp = (value, min, max) => Math.min(Math.max(value, min), max)

function metrics() {
  const doc = document.documentElement
  const viewport = window.innerHeight
  const total = Math.max(doc.scrollHeight, viewport)
  const max = total - viewport
  const height = track.value?.clientHeight || viewport - 120
  const h = Math.max(32, Math.round(height * Math.min(1, viewport / total)))
  const ratio = max > 0 ? clamp(window.scrollY / max, 0, 1) : 0
  return { max, height, h, ratio, top: Math.round((height - h) * ratio) }
}

function sectionAt() {
  const scope = document.querySelector('#page-body, .chapter-text, .article, .verses')
  const nodes = scope?.querySelectorAll('h2, h3, h4') || []
  let text = ''
  for (const node of nodes) {
    if (node.getBoundingClientRect().top <= 96) text = node.textContent.trim()
    else break
  }
  return text.replace(/\s+/g, ' ').slice(0, 90)
}

function update() {
  const m = metrics()
  visible.value = m.max > 160
  thumbTop.value = m.top
  thumbHeight.value = m.h
}

function schedule() {
  if (raf) return
  raf = requestAnimationFrame(() => {
    raf = 0
    update()
  })
}

function showLabel() {
  label.value = sectionAt()
  clearTimeout(labelTimer)
  labelTimer = setTimeout(() => { label.value = '' }, 1200)
}

function onPointerDown(event) {
  if (!track.value) return
  track.value.setPointerCapture?.(event.pointerId)
  drag = true
  active.value = true
  event.preventDefault()
  jump(event)
}

function jump(event) {
  const m = metrics()
  const rect = track.value.getBoundingClientRect()
  const ratio = clamp((event.clientY - rect.top - thumbHeight.value / 2) / Math.max(1, m.height - thumbHeight.value), 0, 1)
  window.scrollTo(0, ratio * m.max)
  showLabel()
}

function onPointerMove(event) {
  if (!drag) return
  jump(event)
}

function onPointerUp(event) {
  if (!drag) return
  drag = null
  active.value = false
  track.value?.releasePointerCapture?.(event.pointerId)
  showLabel()
}

function onScroll() {
  schedule()
  if (!active.value) label.value = ''
}

onMounted(() => {
  update()
  window.addEventListener('scroll', onScroll, { passive: true })
  window.addEventListener('resize', schedule)
  // текст статьи приходит из базы позже первого рендера
  observer = new MutationObserver(schedule)
  observer.observe(document.body, { childList: true, subtree: true })
})

onUnmounted(() => {
  window.removeEventListener('scroll', onScroll)
  window.removeEventListener('resize', schedule)
  observer?.disconnect()
  clearTimeout(labelTimer)
  if (raf) cancelAnimationFrame(raf)
})
</script>

<template>
  <div
    v-show="visible"
    ref="track"
    class="scrollbar"
    :class="{ active }"
    aria-hidden="true"
    @pointerdown="onPointerDown"
    @pointermove="onPointerMove"
    @pointerup="onPointerUp"
    @pointercancel="onPointerUp"
  >
    <div class="scrollbar-thumb" :style="{ height: `${thumbHeight}px`, transform: `translateY(${thumbTop}px)` }"></div>
    <div v-if="label" class="scrollbar-label">{{ label }}</div>
  </div>
</template>
