import type { ToolKey } from './useToolAccess'

export const FIRST_WIN_GUIDANCE: Partial<Record<string, { title: string; description: string; action: string; to: string; tool: ToolKey }>> = {
  visibility: { title: 'Get a clear view of your business', description: 'Start with a simple overview of performance, activity and what needs attention.', action: 'Open business reports', to: '/app/reports', tool: 'reports' },
  sales: { title: 'Capture your next opportunity', description: 'Start by adding a real lead or customer request and keep the next step visible.', action: 'Open your CRM', to: '/app/crm', tool: 'crm' },
  operations: { title: 'Move your work forward', description: 'Create a project or task so the next piece of work has an owner and a clear status.', action: 'Open projects', to: '/app/projects', tool: 'projects' },
  finance: { title: 'See where the money stands', description: 'Start with your finance workspace to record income, expenses and what is due.', action: 'Open finance', to: '/app/finance', tool: 'finance' },
  people: { title: 'Bring your team together', description: 'Review your people directory and invite the colleagues who need to work with you.', action: 'Open people', to: '/app/people', tool: 'people' },
}

export function getFirstWinGuidance(value?: string | null) {
  return value ? FIRST_WIN_GUIDANCE[value] : undefined
}
