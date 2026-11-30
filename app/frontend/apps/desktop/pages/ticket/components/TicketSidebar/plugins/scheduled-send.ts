// Scheduled Send in the desktop view.
//
// The desktop view has no registry for the actions next to "Update", but its
// ticket sidebar picks up every file in this folder. The sidebar gets the
// ticket form, which is all scheduling needs — no core file is replaced.

import TicketSidebarScheduledSend from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarScheduledSend/TicketSidebarScheduledSend.vue'
import { TicketSidebarScreenType } from '#desktop/pages/ticket/types/sidebar.ts'

import type { TicketSidebarPlugin } from './types.ts'

export default <TicketSidebarPlugin>{
  title: __('Send later'),
  component: TicketSidebarScheduledSend,
  permissions: ['ticket.agent'],
  screens: [TicketSidebarScreenType.TicketDetailView],
  views: ['agent'],
  icon: 'clock',
  order: 7000,
}
