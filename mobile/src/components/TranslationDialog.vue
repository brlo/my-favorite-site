<script setup>
// Выбор перевода Библии: название языка и подтип перевода отдельной строкой.
// Переводы одного языка (например, английские NKJV и NRSV) различаются подписью.
import { computed, ref } from 'vue'
import { t } from '../lib/i18n.js'
import { bibleList } from '../lib/manifest.js'
import PickerDialog from './PickerDialog.vue'

const props = defineProps({
  // текущий перевод; для него рисуем отметку и прокручиваем список
  modelValue: { type: String, default: '' },
})
const emit = defineEmits(['choose', 'close'])

const selected = ref(props.modelValue)

// Пока манифест не пришёл, показываем хотя бы текущий перевод,
// чтобы список не открывался пустым.
const items = computed(() => {
  if (bibleList.value.length) return bibleList.value
  return props.modelValue ? [{ tr_code: props.modelValue, title: props.modelValue, desc: '' }] : []
})

function pick(item) {
  selected.value = item.tr_code
  emit('choose', item.tr_code)
}
</script>

<template>
  <PickerDialog :title="t('translation')" dismissible @close="emit('close')">
    <li v-for="b in items" :key="b.tr_code">
      <button
        type="button"
        class="picker-choice"
        :class="{ active: selected === b.tr_code }"
        :aria-pressed="selected === b.tr_code"
        @click="pick(b)"
      >
        <span class="picker-item-body">
          <span class="picker-name">{{ b.title }}</span>
          <span v-if="b.desc" class="picker-item-desc">{{ b.desc }}</span>
        </span>
        <span class="picker-check" aria-hidden="true">{{ selected === b.tr_code ? '✓' : '' }}</span>
      </button>
    </li>
  </PickerDialog>
</template>
