<script setup lang="ts">
import { computed, ref, watch } from 'vue'

import { NotificationTypes, useNotifications } from '#shared/components/CommonNotifications/index.ts'
import type { FormRef, FormValues } from '#shared/components/Form/types.ts'
import { getCSRFToken } from '#shared/server/apollo/utils/csrfToken.ts'
import type { ObjectLike } from '#shared/types/utils.ts'
import { convertToGraphQLId } from '#shared/graphql/utils.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import type { TicketSidebarPlugin } from '#desktop/pages/ticket/components/TicketSidebar/plugins/types.ts'
import TicketSidebarContent from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarContent.vue'

interface Props {
  sidebarPlugin: TicketSidebarPlugin
  ticketId?: number
  ticketUpdatedAt?: string
  form?: FormRef
  isTicketEditable: boolean
}

interface ScheduledFile {
  id: number
  filename: string
  size: number | string
  contentType?: string
}

interface ScheduledArticle {
  id: number
  state: string
  send_at: string
  to?: string
  cc?: string
  subject?: string
  body?: string
  attachments?: ScheduledFile[]
}

const props = defineProps<Props>()

const emit = defineEmits<{
  'pending-count': [number]
}>()

const persistentStates = defineModel<ObjectLike>({ required: true })

const { notify } = useNotifications()

const API = '/api/v1/scheduled_articles'

const request = async <T,>(method: string, url: string, body?: object): Promise<T> => {
  const headers: Record<string, string> = { Accept: 'application/json', 'X-Requested-With': 'XMLHttpRequest' }
  const token = getCSRFToken()
  if (token) headers['X-CSRF-Token'] = token
  if (body) headers['Content-Type'] = 'application/json'

  const response = await fetch(url, {
    method,
    headers,
    credentials: 'same-origin',
    body: body ? JSON.stringify(body) : undefined,
  })
  const data = await response.json().catch(() => ({}))
  if (!response.ok) throw new Error(data.error_human || data.error || response.statusText)

  return data as T
}

const pending = ref<ScheduledArticle[]>([])
const loading = ref(true)

const load = async () => {
  if (!props.ticketId) return
  try {
    const list = await request<ScheduledArticle[]>('GET', `${API}?ticket_id=${props.ticketId}`)
    pending.value = list.filter((entry) => entry.state === 'pending')
    emit('pending-count', pending.value.length)
  } catch {
    // The sidebar stays usable; scheduling reports its own errors.
  } finally {
    loading.value = false
  }
}

watch(() => [props.ticketId, props.ticketUpdatedAt], load, { immediate: true })

// --- the reply being written -------------------------------------------------

const replyOpen = computed(() => !!props.form?.flags?.newArticlePresent)

const article = (): FormValues | undefined => props.form?.values?.article as FormValues | undefined

const list = (value: unknown) =>
  (Array.isArray(value) ? value : String(value || '').split(','))
    .map((entry) => String(entry).trim())
    .filter(Boolean)

// <input type="datetime-local"> wants local time without a zone.
const localInputValue = (date: Date) => {
  const pad = (number: number) => String(number).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}

const inOneHour = () => new Date(Date.now() + 60 * 60 * 1000)

const tomorrowMorning = () => {
  const date = new Date()
  date.setDate(date.getDate() + 1)
  date.setHours(8, 0, 0, 0)
  return date
}

const sendAt = ref(localInputValue(inOneHour()))
const scheduling = ref(false)

// The suggestion is made when a reply is opened, not when the page was loaded.
watch(replyOpen, (open) => {
  if (open) sendAt.value = localInputValue(inOneHour())
})

const formatWhen = (iso: string) => {
  const date = new Date(iso)
  return Number.isNaN(date.getTime())
    ? iso
    : date.toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })
}

const fail = (message: string) => notify({ type: NotificationTypes.Error, message })

// Closes the reply the same way discarding it does: reset the article group,
// the form updater then reports that no article is present any more.
const closeReply = () => {
  props.form?.findNodeByName('article')?.reset()
  props.form?.triggerFormUpdater()
}

const schedule = async () => {
  const values = article()
  if (!replyOpen.value || !values) return fail(__('Please write the reply first.'))
  if (values.articleType !== 'email') return fail(__('Scheduling works for email replies only.'))

  const body = String(values.body || '')
  if (!body.replace(/<[^>]*>/g, '').trim()) return fail(__('Please write the reply first.'))

  const to = list(values.to)
  if (!to.length) return fail(__('Please fill in a recipient in the To field.'))

  const when = new Date(sendAt.value)
  if (Number.isNaN(when.getTime())) return fail(__('Please pick a point in time.'))
  if (when <= new Date()) return fail(__('The chosen time is in the past.'))

  scheduling.value = true
  try {
    await request('POST', API, {
      ticket_id: props.ticketId,
      type: 'email',
      sender: 'Agent',
      subject: values.subject || '',
      body,
      content_type: 'text/html',
      to: to.join(', '),
      cc: list(values.cc).join(', '),
      send_at: when.toISOString(),
      form_id: props.form?.formId,
      attachment_names: ((values.attachments as { name: string }[]) || []).map((file) => file.name),
    })
    notify({ type: NotificationTypes.Success, message: __('Reply scheduled.') })
    closeReply()
    sendAt.value = localInputValue(inOneHour())
    await load()
  } catch (error) {
    fail(error instanceof Error ? error.message : __('Scheduling failed.'))
  } finally {
    scheduling.value = false
  }
}

const discard = async (entry: ScheduledArticle) => {
  try {
    await request('DELETE', `${API}/${entry.id}`)
    notify({ type: NotificationTypes.Success, message: __('Scheduled reply discarded.') })
    await load()
  } catch (error) {
    fail(error instanceof Error ? error.message : __('Scheduling failed.'))
  }
}

// Taking a reply back: the scheduled copy is dropped and the text goes back
// into the reply form, like taking a letter out of the postbox. The desktop
// view offers packages no hook into the submit, so unlike the classic view the
// schedule cannot survive the edit; the message says so plainly.
const takeBack = async (entry: ScheduledArticle) => {
  if (replyOpen.value) return fail(__('Please send or discard the open reply first.'))

  try {
    // Files first: if they cannot be loaded, the reply stays scheduled.
    const { attachments } = await request<{ attachments: ScheduledFile[] }>(
      'POST',
      `${API}/${entry.id}/import_attachments`,
      { form_id: props.form?.formId },
    )
    await request('DELETE', `${API}/${entry.id}`)
    const node = props.form?.findNodeByName('article')
    node?.input({
      ...((node.value as FormValues) || {}),
      articleType: 'email',
      internal: false,
      to: list(entry.to),
      cc: list(entry.cc),
      subject: entry.subject || '',
      body: entry.body || '',
      attachments: attachments.map((file) => ({
        id: convertToGraphQLId('Store', file.id),
        name: file.filename,
        size: Number(file.size),
        type: file.contentType,
      })),
    })
    props.form?.triggerFormUpdater()
    notify({
      type: NotificationTypes.Success,
      message: __('Schedule removed — Update now sends right away. Pick a time here to schedule it again.'),
    })
    await load()
  } catch (error) {
    fail(error instanceof Error ? error.message : __('Scheduling failed.'))
  }
}

const inputClass =
  'w-full rounded-lg bg-blue-200 px-2.5 py-1.5 text-sm text-black outline-hidden dark:bg-gray-700 dark:text-white'
</script>

<template>
  <TicketSidebarContent
    v-model="persistentStates.scrollPosition"
    :title="sidebarPlugin.title"
    :icon="sidebarPlugin.icon"
  >
    <CommonLoader :loading="loading">
      <div class="space-y-6" tabindex="-1">
        <div v-if="isTicketEditable" class="space-y-2" role="group">
          <CommonLabel size="small" class="block text-muted!">
            {{
              replyOpen
                ? $t('Send the email reply you are writing at a later point in time:')
                : $t('Write an email reply first, then choose here when it should go out.')
            }}
          </CommonLabel>
          <input
            v-model="sendAt"
            type="datetime-local"
            :class="inputClass"
            :aria-label="$t('Send at')"
            :disabled="!replyOpen"
          />
          <div class="flex flex-wrap gap-2">
            <CommonButton size="small" variant="secondary" :disabled="!replyOpen" @click="sendAt = localInputValue(inOneHour())">
              {{ $t('In one hour') }}
            </CommonButton>
            <CommonButton size="small" variant="secondary" :disabled="!replyOpen" @click="sendAt = localInputValue(tomorrowMorning())">
              {{ $t('Tomorrow 8:00') }}
            </CommonButton>
          </div>
          <CommonButton
            size="medium"
            variant="primary"
            class="block w-full"
            prefix-icon="clock"
            :disabled="!replyOpen || scheduling"
            @click="schedule"
          >
            {{ $t('Schedule') }}
          </CommonButton>
        </div>

        <div v-if="pending.length" class="space-y-4" role="group">
          <CommonLabel size="small" class="text-muted! uppercase">{{ $t('Scheduled replies') }}</CommonLabel>
          <div v-for="entry in pending" :key="entry.id" class="space-y-1">
            <CommonLabel class="block">{{ $t('Scheduled for') }} {{ formatWhen(entry.send_at) }}</CommonLabel>
            <CommonLabel size="small" class="block text-muted!">{{ entry.to }}</CommonLabel>
            <CommonLabel v-if="entry.subject" size="small" class="block">{{ entry.subject }}</CommonLabel>
            <CommonLabel
              v-for="file in entry.attachments"
              :key="file.id"
              size="small"
              class="block"
              prefix-icon="paperclip"
            >
              {{ file.filename }}
            </CommonLabel>
            <div v-if="isTicketEditable" class="flex gap-2">
              <CommonButton size="small" variant="secondary" prefix-icon="pencil" @click="takeBack(entry)">
                {{ $t('Edit') }}
              </CommonButton>
              <CommonButton size="small" variant="remove" prefix-icon="trash3" @click="discard(entry)">
                {{ $t('Discard') }}
              </CommonButton>
            </div>
          </div>
        </div>
      </div>
    </CommonLoader>
  </TicketSidebarContent>
</template>
