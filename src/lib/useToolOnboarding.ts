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
/**
 * Tool guidance describes safe starting points, not guaranteed automation.
 * Keep copy accurate when modules, integrations or plan entitlements vary.
 */
export const TOOL_ONBOARDING_CONTENT: Record<string, { title: string; body: string; cta?: string }> = {
  dashboard: {
    title: 'Your business overview',
    body: 'Review the activity and work available to your role. Check dates and source details before acting.',
  },
  chat: {
    title: 'Keep team conversations together',
    body: 'Use channels to share context, questions and decisions where the right teammates can find them.',
  },
  tasks: {
    title: 'Turn work into clear next steps',
    body: 'Capture a task, assign an owner and set a due date so everyone knows what needs to happen next.',
    cta: 'Create a task',
  },
  calendar: {
    title: 'Plan the work ahead',
    body: 'Keep important dates and meetings visible. Check the time, attendees and details before sending an invitation.',
    cta: 'Open calendar',
  },
  'time-tracking': {
    title: 'Keep a record of work time',
    body: 'Record time where this feature is enabled. Review entries before using them for payroll or client billing.',
  },
  knowledge: {
    title: 'Keep useful knowledge close',
    body: 'Store operating notes and reference material your team can access according to workspace permissions.',
  },
  tickets: {
    title: 'Keep requests visible',
    body: 'Track requests and issues, assign responsibility and keep the current status understandable.',
  },
  crm: {
    title: 'Keep customer relationships organized',
    body: 'Organize customer and prospect records. Record conversations and the next follow-up when they happen.',
    cta: 'Open CRM',
  },
  social: {
    title: 'Prepare social content carefully',
    body: 'Prepare content for connected channels. Review the copy, audience and schedule before publishing.',
  },
  projects: {
    title: 'Give delivery a clear shape',
    body: 'Organize work with projects, tasks, owners and milestones. Keep scope and progress current.',
    cta: 'Open projects',
  },
  finance: {
    title: 'Understand your financial records',
    body: 'Review invoices, payments and financial records available to your role. Confirm amounts and source records before making decisions.',
    cta: 'Open finance',
  },
  people: {
    title: 'Make team responsibilities clear',
    body: 'Manage team information and invitations according to your role and workspace permissions.',
  },
  inventory: {
    title: 'Keep stock records trustworthy',
    body: 'Maintain inventory and purchasing records. Verify quantities against actual receipts and movements.',
  },
  meetings: {
    title: 'Make meetings lead to clear actions',
    body: 'Prepare meetings, record decisions and track follow-up actions where these capabilities are enabled.',
    cta: 'Open calendar',
  },
  payroll: {
    title: 'Review payroll information carefully',
    body: 'Check source hours, salary details and approvals before finalizing payroll information.',
  },
  approvals: {
    title: 'Make decisions with the right context',
    body: 'Review the request, supporting information and your delegated authority before approving or declining.',
  },
  reports: {
    title: 'Read reports with context',
    body: 'Check the reporting period and source coverage. Missing information is unknown, not zero.',
  },
  settings: {
    title: 'Configure your workspace safely',
    body: 'Manage settings available to your role. Sensitive changes may require an owner or administrator.',
  },
}
