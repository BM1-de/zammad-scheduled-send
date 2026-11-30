<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'

import { usePersistentStates } from '#desktop/pages/ticket/composables/usePersistentStates.ts'
import {
  type TicketSidebarEmits,
  type TicketSidebarProps,
  TicketSidebarButtonBadgeType,
} from '#desktop/pages/ticket/types/sidebar.ts'

import TicketSidebarWrapper from '../TicketSidebarWrapper.vue'

import TicketSidebarScheduledSendContent from './TicketSidebarScheduledSendContent.vue'

const props = defineProps<TicketSidebarProps>()
const emit = defineEmits<TicketSidebarEmits>()

const { persistentStates } = usePersistentStates()

const pendingCount = ref(0)

const badge = computed(() =>
  pendingCount.value
    ? {
        label: __('Scheduled replies'),
        type: TicketSidebarButtonBadgeType.Default,
        value: pendingCount.value,
      }
    : undefined,
)

const isTicketEditable = computed(() => props.context.isTicketEditable?.value ?? false)

onMounted(() => emit('show'))
</script>

<template>
  <TicketSidebarWrapper
    :key="sidebar"
    :sidebar="sidebar"
    :sidebar-plugin="sidebarPlugin"
    :selected="selected"
    :badge="badge"
  >
    <TicketSidebarScheduledSendContent
      v-model="persistentStates"
      :sidebar-plugin="sidebarPlugin"
      :ticket-id="context.ticket?.value?.internalId"
      :ticket-updated-at="context.ticket?.value?.updatedAt"
      :form="context.form"
      :is-ticket-editable="isTicketEditable"
      @pending-count="pendingCount = $event"
    />
  </TicketSidebarWrapper>
</template>
