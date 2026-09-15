export type LifecycleCategory = 'instant' | 'duration' | 'workflow' | 'transaction' | 'scheduled' | 'recurring'
export type LifecycleState = 'open' | 'active' | 'paused' | 'blocked' | 'completed' | 'cancelled' | 'rejected' | 'failed' | 'expired' | 'reversed'

export type LifecycleDefinition = {
  key: string
  label: string
  category: LifecycleCategory
  initialState: LifecycleState
  terminalStates: readonly LifecycleState[]
  recoverableStates?: readonly LifecycleState[]
}

const duration = (key: string, label: string): LifecycleDefinition => ({ key, label, category: 'duration', initialState: 'open', terminalStates: ['completed','cancelled'], recoverableStates: ['paused','blocked'] })
const workflow = (key: string, label: string): LifecycleDefinition => ({ key, label, category: 'workflow', initialState: 'open', terminalStates: ['completed','cancelled','rejected','expired'], recoverableStates: ['paused','blocked'] })
const transaction = (key: string, label: string): LifecycleDefinition => ({ key, label, category: 'transaction', initialState: 'open', terminalStates: ['completed','cancelled','failed','reversed'], recoverableStates: ['blocked'] })
const scheduled = (key: string, label: string): LifecycleDefinition => ({ key, label, category: 'scheduled', initialState: 'open', terminalStates: ['completed','cancelled','expired'], recoverableStates: ['paused','blocked'] })

/** Canonical lifecycle vocabulary used by UI and future domain adapters. */
export const EVENT_LIFECYCLE_REGISTRY: readonly LifecycleDefinition[] = [
  duration('attendance', 'Attendance'), duration('attendance_break', 'Attendance break'), duration('meeting', 'Meeting'), duration('work_session', 'Work session'), duration('field_visit', 'Field visit'),
  workflow('task', 'Task'), workflow('project', 'Project'), workflow('leave', 'Leave'), workflow('lead', 'Lead'), workflow('opportunity', 'Opportunity'), workflow('request', 'Request'), workflow('quote', 'Quote'), workflow('support_case', 'Support case'), workflow('complaint', 'Complaint'), workflow('approval', 'Approval'), workflow('contract', 'Contract'), workflow('customer_onboarding', 'Customer onboarding'), workflow('training', 'Training'), workflow('interview', 'Interview'),
  transaction('invoice', 'Invoice'), transaction('payment', 'Payment'), transaction('expense', 'Expense'), transaction('purchase', 'Purchase'), transaction('order', 'Order'), transaction('refund', 'Refund'), transaction('subscription', 'Subscription'), transaction('inventory_movement', 'Inventory movement'), transaction('delivery', 'Delivery'),
  scheduled('appointment', 'Appointment'), scheduled('campaign', 'Campaign'), scheduled('follow_up', 'Follow-up'), scheduled('payroll_run', 'Payroll run'), scheduled('performance_review', 'Performance review'),
]

export function getLifecycleDefinition(key: string) { return EVENT_LIFECYCLE_REGISTRY.find(definition => definition.key === key) ?? null }
export function isTerminalState(state: LifecycleState) { return ['completed','cancelled','rejected','failed','expired','reversed'].includes(state) }
export function requiresClosure(state: LifecycleState) { return ['open','active','paused','blocked'].includes(state) }

/** UI invariant: an active/open event always exposes a valid next action or recovery path. */
export function lifecycleActionFor(state: LifecycleState): 'continue' | 'pause' | 'close' | 'recover' | 'none' {
  if (state === 'blocked' || state === 'paused') return 'recover'
  if (state === 'open') return 'continue'
  if (state === 'active') return 'close'
  return 'none'
}
