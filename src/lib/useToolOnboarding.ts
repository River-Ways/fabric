import { useState, useEffect, useCallback } from 'react'

const STORAGE_PREFIX = 'avenize_tool_onboarding_v2:'
type SeenTools = Record<string, true>

export function getToolOnboardingStorageKey(userId: string): string {
  return STORAGE_PREFIX + encodeURIComponent(userId)
}

const TOOL_ONBOARDING_DESTINATIONS: Record<string, string> = {
  dashboard: '/app',
  chat: '/app/chat',
  tasks: '/app/tasks',
  calendar: '/app/calendar',
  crm: '/app/crm',
  projects: '/app/projects',
  finance: '/app/finance',
  meetings: '/app/calendar',
}

export function getToolOnboardingDestination(toolKey: string): string | null {
  return TOOL_ONBOARDING_DESTINATIONS[toolKey] ?? null
}

export function sanitizeSeenTools(parsed: unknown): SeenTools {
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return {}
  return Object.fromEntries(
    Object.entries(parsed as Record<string, unknown>)
      .filter(([key, value]) => key.length > 0 && key.length <= 100 && value === true)
      .slice(0, 200),
  ) as SeenTools
}

function getSeen(userId: string): SeenTools {
  if (typeof window === 'undefined') return {}
  try {
    const parsed: unknown = JSON.parse(window.localStorage.getItem(getToolOnboardingStorageKey(userId)) || '{}')
    return sanitizeSeenTools(parsed)
  } catch {
    return {}
  }
}

function saveSeen(userId: string, seen: SeenTools) {
  if (typeof window === 'undefined') return
  try {
    window.localStorage.setItem(getToolOnboardingStorageKey(userId), JSON.stringify(seen))
  } catch {
    // A storage failure must never block access to a workspace tool.
  }
}

/**
 * Tracks first-visit guidance per authenticated account, not per browser.
 * A different user on a shared device receives their own guidance state.
 */
export function useToolOnboarding(toolKey: string, userId: string | null) {
  const [shouldShow, setShouldShow] = useState(false)

  useEffect(() => {
    if (!toolKey || !userId) {
      setShouldShow(false)
      return
    }
    setShouldShow(!getSeen(userId)[toolKey])
  }, [toolKey, userId])

  const markSeen = useCallback(() => {
    if (!toolKey || !userId) return
    const seen = getSeen(userId)
    seen[toolKey] = true
    saveSeen(userId, seen)
    setShouldShow(false)
  }, [toolKey, userId])

  return { shouldShow, markSeen }
}

/**
 * Onboarding content for each tool, written in the persona's voice.
 * Kept short — one headline, one line of guidance, one suggested action.
 */
export const TOOL_ONBOARDING_CONTENT: Record<string, { title: string; body: string; cta?: string }> = {
  dashboard: {
    title: 'Your command center',
    body: 'See revenue, deals, and team activity at a glance. The numbers here are live from your invoices, CRM, and projects.',
    cta: 'Explore your dashboard',
  },
  chat: {
    title: 'Team chat — pick up where email left off',
    body: 'Create channels for projects or departments, send messages in real time, and @mention teammates. Try creating a channel for your team.',
    cta: 'Create a channel',
  },
  tasks: {
    title: 'Turn conversations into action',
    body: 'Create tasks, assign them to teammates, and track them to completion. Tasks link to projects and deals automatically.',
    cta: 'Create your first task',
  },
  calendar: {
    title: 'Your shared calendar',
    body: 'Schedule meetings, set reminders, and see everyone\u2019s availability. Meeting invites notify attendees automatically.',
    cta: 'Schedule a meeting',
  },
  'time-tracking': {
    title: 'Track time, automatically',
    body: 'Clock in and out, and your hours flow straight to payroll. Project time is billed to the right client without spreadsheets.',
  },
  knowledge: {
    title: 'Your team\u2019s playbook',
    body: 'Write SOPs, policies, and guides here. Search across all documents, and share the right doc with the right person.',
  },
  tickets: {
    title: 'Support tickets, organized',
    body: 'Customer issues land here as tickets. Assign, prioritize, and resolve \u2014 every response is tracked for quality.',
  },
  crm: {
    title: 'Your sales pipeline',
    body: 'Add contacts, create deals, and watch them move from lead to won. Every interaction is logged automatically.',
    cta: 'Add a contact',
  },
  social: {
    title: 'Social media, scheduled',
    body: 'Plan and schedule posts across platforms. See engagement and respond to comments without leaving Avenize.',
  },
  projects: {
    title: 'Projects that stay on track',
    body: 'Create projects, break them into tasks, assign owners, and track progress. Budgets and timelines update in real time.',
    cta: 'Create a project',
  },
  finance: {
    title: 'Invoices, payments, and cash flow',
    body: 'Create invoices, record payments, and see your cash position. VAT and WHT are calculated automatically for Nigerian businesses.',
    cta: 'Create an invoice',
  },
  people: {
    title: 'Your team, organized',
    body: 'Manage staff records, departments, and roles. Onboard new hires and track performance \u2014 all in one place.',
  },
  inventory: {
    title: 'Stock and procurement',
    body: 'Track products, receive purchase orders, and monitor stock levels. Low-stock alerts keep you ahead of shortages.',
  },
  meetings: {
    title: 'Plan and run meetings',
    body: 'Create meetings with agendas, invite attendees, and send reminders. Notes and action items are saved automatically.',
    cta: 'Schedule a meeting',
  },
  payroll: {
    title: 'Payroll, simplified',
    body: 'Run payroll based on time tracking and salary records. Payslips are generated and taxes are calculated automatically.',
  },
  approvals: {
    title: 'Approval workflows',
    body: 'Requests for purchases, leave, and expenses flow here for approval. Set up multi-level approval rules per amount.',
  },
  reports: {
    title: 'Reports and insights',
    body: 'See how your business is doing across sales, finance, and operations. Export reports for board meetings or accountants.',
  },
  settings: {
    title: 'Configure Avenize',
    body: 'Manage billing, security, and your workspace setup. Only admins see this section.',
  },
}
