<script setup>
import { toast } from '../lib/toast.js'
</script>

<template>
  <div v-if="toast.message" class="toast" role="status">{{ toast.message }}</div>
</template>
