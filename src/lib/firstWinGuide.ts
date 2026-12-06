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
    description: 'Capture a real lead and keep the next customer follow-up visible.',
    actionLabel: 'Add your first lead',
    destination: '/app/leads',
    requiredTool: 'crm',
    requiredModule: 'crm',
  },
  operations: {
    key: 'operations',
    title: 'Keep work moving',
    description: 'Create the next real action and give it a clear owner and due date.',
    actionLabel: 'Create your first task',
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
    description: 'Set up your team and make responsibilities clear from the start.',
    actionLabel: 'Set up your team',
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
