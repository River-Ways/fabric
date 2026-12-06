export type FirstWinKey = 'visibility' | 'sales' | 'operations' | 'finance' | 'people'
export type FirstWinTool = 'reports' | 'crm' | 'tasks' | 'finance' | 'people'
export type FirstWinModule = 'reports' | 'crm' | 'tasks' | 'finance' | 'hr'

export interface FirstWinGuideDefinition {
  key: FirstWinKey
  title: string
  description: string
  actionLabel: string
  destination: string
  requiredTool: FirstWinTool
  requiredModule: FirstWinModule
}

const GUIDES: Record<FirstWinKey, FirstWinGuideDefinition> = {
  visibility: {
    key: 'visibility',
    title: 'See what is happening',
    description: 'Review your business activity and choose one real thing that needs your attention.',
    actionLabel: 'Open business reports',
    destination: '/app/reports',
    requiredTool: 'reports',
    requiredModule: 'reports',
  },
  sales: {
    key: 'sales',
    title: 'Start with your next customer',
    description: 'Review your customer pipeline and keep the next real follow-up visible.',
    actionLabel: 'Open leads',
    destination: '/app/leads',
    requiredTool: 'crm',
    requiredModule: 'crm',
  },
  operations: {
    key: 'operations',
    title: 'Keep work moving',
    description: 'Review the next real action and make its owner and due date clear.',
    actionLabel: 'Open tasks',
    destination: '/app/tasks',
    requiredTool: 'tasks',
    requiredModule: 'tasks',
  },
  finance: {
    key: 'finance',
    title: 'See your money clearly',
    description: 'Review your financial position and record the next real business transaction.',
    actionLabel: 'Open finance',
    destination: '/app/finance',
    requiredTool: 'finance',
    requiredModule: 'finance',
  },
  people: {
    key: 'people',
    title: 'Bring your team into the picture',
    description: 'Review team membership and make responsibilities clear across the work.',
    actionLabel: 'Open your team',
    destination: '/app/people',
    requiredTool: 'people',
    requiredModule: 'hr',
  },
}

export function getFirstWinGuide(value: string | null | undefined): FirstWinGuideDefinition | null {
  if (!value) return null
  return GUIDES[value as FirstWinKey] ?? null
}

export function getFirstWinPresentation(
  guide: FirstWinGuideDefinition,
  hasAccess: boolean,
): Pick<FirstWinGuideDefinition, 'description' | 'actionLabel' | 'destination'> {
  if (hasAccess) {
    return {
      description: guide.description,
      actionLabel: guide.actionLabel,
      destination: guide.destination,
    }
  }
  return {
    description: 'This area is not currently active in your workspace. Start with your business overview, or ask an administrator about access.',
    actionLabel: 'Open business overview',
    destination: '/app',
  }
}
