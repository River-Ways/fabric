// Support Command Centre — client contract.
//
// The case record is the canonical `tickets` row. Everything here is a thin
// wrapper over a tenant-guarded RPC (or a direct RLS-scoped read where the table
// already carries the correct policy). No mock data, no client-side decisions
// about payment, SLA or approval: the server is the authority.

import { supabase } from './supabase'

export type SupportStatusCategory = 'open' | 'active' | 'waiting' | 'resolved' | 'closed'
export type SlaState = 'pending' | 'on_track' | 'at_risk' | 'met' | 'breached'
export type FirstResponseState = 'pending' | 'on_track' | 'at_risk' | 'met' | 'breached'

export interface SupportStatus {
  key: string
  label: string
  category: SupportStatusCategory
  sort_order: number
  is_terminal: boolean
}

export interface SupportPriority {
  key: string
  label: string
  weight: number
}

export interface SupportCase {
  id: string
  ticket_number: string | null
  subject: string
  description?: string | null
  status: string
  priority: string
  priority_weight?: number
  source: string | null
  category: string | null
  customer_name: string | null
  customer_email: string | null
  contact_id: string | null
  deal_id?: string | null
  invoice_id?: string | null
  task_id?: string | null
  conversation_id?: string | null
  project_id?: string | null
  contact_name?: string | null
  contact_email?: string | null
  contact_company?: string | null
  assignee_id: string | null
  assignee_name?: string | null
  created_at: string
  updated_at: string
  first_response_at: string | null
  first_response_due_at: string | null
  resolution_due_at: string | null
  resolved_at: string | null
  closed_at: string | null
  journey_stage_key: string | null
  escalated_at: string | null
  satisfaction_rating: number | null
  sla_state: SlaState
  first_response_state: FirstResponseState
  reply_count: number
  steps_completed: number
  steps_total: number
}

export interface SupportCounts {
  total: number
  open: number
  active: number
  waiting: number
  resolved: number
  breached: number
  at_risk: number
  unassigned: number
}

export interface SupportBoard {
  statuses: SupportStatus[]
  priorities: SupportPriority[]
  cases: SupportCase[]
  counts: SupportCounts
}

export interface SupportReply {
  id: string
  ticket_id: string
  sender_type: 'staff' | 'customer'
  sender_id: string | null
  sender_name: string
  content: string
  is_internal: boolean
  created_at: string
}

export interface SupportActivity {
  id: string
  ticket_id: string
  staff_id: string | null
  action: string
  details: Record<string, unknown> | null
  created_at: string
}

export interface SupportStep {
  id: string
  case_id: string
  stage_key: string
  sort_order: number
  status: 'pending' | 'active' | 'completed' | 'blocked'
  assignee_id: string | null
  due_at: string | null
  started_at: string | null
  completed_at: string | null
  approval_required: boolean
  approved_by: string | null
  approved_at: string | null
  note: string | null
  assignee_name?: string | null
  overdue?: boolean
}

export interface SupportSuggestion {
  id: string
  business_id: string
  case_id: string
  kind: 'summary' | 'kb_recommendation' | 'reply' | 'next_action' | 'repeat_issue' | 'escalation'
  title: string
  body: string
  evidence: Record<string, unknown>
  action: { type?: string; [key: string]: unknown }
  confidence: number | null
  status: 'proposed' | 'applied' | 'dismissed' | 'expired'
  proposed_by: string | null
  applied_by: string | null
  applied_at: string | null
  created_at: string
}

export interface SupportCaseDetail {
  case: SupportCase
  contact: { id: string; name: string; email: string | null; phone: string | null; company: string | null } | null
  assignee_name: string | null
  sla_state: SlaState
  first_response_state: FirstResponseState
  replies: SupportReply[]
  activity: SupportActivity[]
  journey: SupportStep[]
  suggestions: SupportSuggestion[]
}

export interface SupportSlaPolicy {
  id: string
  name: string
  priority_key: string | null
  first_response_minutes: number
  resolution_minutes: number
  is_default: boolean
}

export interface SupportJourneyStage {
  id: string
  stage_key: string
  label: string
  sort_order: number
  owner_role: string
  requires_approval: boolean
  is_terminal: boolean
}

export interface SupportConfig {
  statuses: Array<SupportStatus & { id: string; is_default: boolean }>
  priorities: Array<SupportPriority & { id: string; is_default: boolean }>
  sla_policies: SupportSlaPolicy[]
  journey_stages: SupportJourneyStage[]
}

export interface SupportInsights {
  period_days: number
  totals: {
    total: number
    open: number
    active: number
    waiting: number
    resolved: number
    closed: number
  }
  first_response: { avg_minutes: number | null; sample: number; due: number; breaches: number }
  resolution: { avg_minutes: number | null; sample: number; resolved_in_period: number }
  sla: { evaluated: number; met: number; breached: number; compliance_pct: number | null }
  team: Array<{
    name: string
    assignee_id: string
    open_cases: number
    resolved_cases: number
    avg_resolution_minutes: number | null
  }>
  trend: Array<{ day: string; opened: number; resolved: number }>
  csat: { avg_rating: number | null; responses: number }
  repeat_customers: Array<{ customer_key: string; customer_name: string | null; cases: number }>
}

export interface SupportStaffOption {
  id: string
  name: string
  email: string | null
  role: string
}

export interface SupportContactOption {
  id: string
  name: string
  email: string | null
  company: string | null
}

export interface MutationResult<T = unknown> {
  ok: boolean
  error?: string
  data?: T
}

// ── Pure display logic (unit-tested; mirrors the SQL authority) ─────────────

export const SLA_STATE_LABEL: Record<SlaState, string> = {
  pending: 'No SLA',
  on_track: 'On track',
  at_risk: 'At risk',
  met: 'Met',
  breached: 'Breached',
}

export type Tone = 'success' | 'warning' | 'danger' | 'muted' | 'primary'

export function slaTone(state: SlaState): Tone {
  if (state === 'met') return 'success'
  if (state === 'on_track') return 'primary'
  if (state === 'at_risk') return 'warning'
  if (state === 'breached') return 'danger'
  return 'muted'
}

export function formatMinutes(minutes: number | null | undefined): string {
  if (minutes === null || minutes === undefined || !Number.isFinite(minutes)) return '—'
  const value = Math.max(0, Math.round(minutes))
  if (value < 60) return `${value}m`
  const hours = Math.floor(value / 60)
  const rest = value % 60
  if (hours < 24) return rest ? `${hours}h ${rest}m` : `${hours}h`
  const days = Math.floor(hours / 24)
  const remaining = hours % 24
  return remaining ? `${days}d ${remaining}h` : `${days}d`
}

/**
 * Mirrors support_sla_state. Used for optimistic display only; the server value
 * is what the board renders once loaded.
 */
export function deriveSlaState(
  createdAt: string | null,
  resolvedAt: string | null,
  resolutionDueAt: string | null,
  now: Date = new Date(),
): SlaState {
  if (!resolutionDueAt) return 'pending'
  const due = new Date(resolutionDueAt).getTime()
  if (Number.isNaN(due)) return 'pending'
  if (resolvedAt) {
    const resolved = new Date(resolvedAt).getTime()
    return resolved > due ? 'breached' : 'met'
  }
  const current = now.getTime()
  if (current > due) return 'breached'
  const created = createdAt ? new Date(createdAt).getTime() : current
  const window = Math.max(1, due - created)
  return due - current < window * 0.25 ? 'at_risk' : 'on_track'
}

/**
 * Mirrors the server rule: closing a case that was never resolved is a
 * consequential action and needs a manager-level actor.
 */
export function canTransition(
  fromCategory: SupportStatusCategory | null | undefined,
  toCategory: SupportStatusCategory | null | undefined,
  role: string | null | undefined,
): { allowed: boolean; reason?: string } {
  if (!toCategory) return { allowed: false, reason: 'Unknown status' }
  if (toCategory === 'closed' && fromCategory && fromCategory !== 'resolved' && fromCategory !== 'closed') {
    if (!['owner', 'admin', 'manager'].includes(role ?? '')) {
      return { allowed: false, reason: 'Closing an unresolved case needs an owner, admin or manager.' }
    }
  }
  return { allowed: true }
}

export function isConsequentialSuggestion(actionType: string | undefined): boolean {
  return actionType === 'escalate' || actionType === 'set_priority'
}

export function stageProgress(steps: Array<{ status: string }>): { completed: number; total: number; pct: number } {
  const total = steps.length
  const completed = steps.filter((step) => step.status === 'completed').length
  return { completed, total, pct: total === 0 ? 0 : Math.round((completed / total) * 100) }
}

export function caseMatchesQuery(item: SupportCase, query: string): boolean {
  const needle = query.trim().toLowerCase()
  if (!needle) return true
  return [item.subject, item.ticket_number, item.customer_name, item.contact_name, item.assignee_name]
    .filter(Boolean)
    .some((value) => String(value).toLowerCase().includes(needle))
}

export function groupCasesByStatus(cases: SupportCase[], statuses: SupportStatus[]): Array<{ status: SupportStatus; cases: SupportCase[] }> {
  return statuses.map((status) => ({
    status,
    cases: cases.filter((item) => item.status === status.key),
  }))
}

export function isDetailForSelection(
  selectedId: string | null,
  detail: SupportCaseDetail | null,
): detail is SupportCaseDetail {
  return Boolean(selectedId && detail && detail.case.id === selectedId)
}

export function resolveActiveCase(
  selectedId: string | null,
  detail: SupportCaseDetail | null,
): SupportCase | null {
  return isDetailForSelection(selectedId, detail) ? detail.case : null
}

export function canAdvanceStep(step: Pick<SupportStep, 'status'>): boolean {
  return step.status === 'active'
}

export function sortBySlaRisk(cases: SupportCase[]): SupportCase[] {
  const rank: Record<SlaState, number> = { breached: 0, at_risk: 1, on_track: 2, pending: 3, met: 4 }
  return [...cases].sort((a, b) => {
    const bySla = rank[a.sla_state] - rank[b.sla_state]
    if (bySla !== 0) return bySla
    return new Date(b.updated_at).getTime() - new Date(a.updated_at).getTime()
  })
}

// ── RPC wrappers ────────────────────────────────────────────────────────────

async function readRpc<T>(name: string, args: Record<string, unknown>): Promise<T | null> {
  try {
    const { data, error } = await supabase.rpc(name, args)
    if (error) return null
    return (data as T) ?? null
  } catch {
    return null
  }
}

async function writeRpc<T = unknown>(name: string, args: Record<string, unknown>): Promise<MutationResult<T>> {
  try {
    const { data, error } = await supabase.rpc(name, args)
    if (error) return { ok: false, error: error.message }
    return { ok: true, data: (data as T) ?? undefined }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'The request could not be completed.' }
  }
}

export function fetchSupportBoard(businessId: string, limit = 300): Promise<SupportBoard | null> {
  return readRpc<SupportBoard>('support_case_board', { p_business_id: businessId, p_limit: limit })
}

export function fetchSupportCaseDetail(caseId: string): Promise<SupportCaseDetail | null> {
  return readRpc<SupportCaseDetail>('support_case_detail', { p_case_id: caseId })
}

export function fetchSupportConfig(businessId: string): Promise<SupportConfig | null> {
  return readRpc<SupportConfig>('support_case_config', { p_business_id: businessId })
}

export function fetchSupportInsights(businessId: string, days = 30): Promise<SupportInsights | null> {
  return readRpc<SupportInsights>('support_insights', { p_business_id: businessId, p_days: days })
}

export function fetchSupportSuggestions(caseId: string, kinds?: string[]): Promise<SupportSuggestion[] | null> {
  return readRpc<SupportSuggestion[]>('support_ai_suggest', { p_case_id: caseId, p_kinds: kinds ?? null })
}

export interface CreateSupportCaseInput {
  businessId: string
  subject: string
  description?: string
  priority?: string
  source?: string
  contactId?: string | null
  customerName?: string | null
  customerEmail?: string | null
  assigneeId?: string | null
  category?: string | null
}

export function createSupportCase(input: CreateSupportCaseInput) {
  return writeRpc<SupportCase>('support_case_create', {
    p_business_id: input.businessId,
    p_subject: input.subject,
    p_description: input.description ?? null,
    p_priority: input.priority ?? null,
    p_source: input.source ?? 'in_app',
    p_contact_id: input.contactId ?? null,
    p_customer_name: input.customerName ?? null,
    p_customer_email: input.customerEmail ?? null,
    p_assignee_id: input.assigneeId ?? null,
    p_category: input.category ?? null,
  })
}

export function updateSupportCase(
  caseId: string,
  patch: { subject?: string; description?: string; category?: string; priority?: string; contactId?: string | null },
) {
  return writeRpc('support_case_update', {
    p_case_id: caseId,
    p_subject: patch.subject ?? null,
    p_description: patch.description ?? null,
    p_category: patch.category ?? null,
    p_priority: patch.priority ?? null,
    p_contact_id: patch.contactId ?? null,
  })
}

export function transitionSupportCase(caseId: string, status: string, note?: string) {
  return writeRpc<{ ok: boolean; status: string; sla_state?: SlaState }>('support_case_transition', {
    p_case_id: caseId,
    p_status: status,
    p_note: note ?? null,
  })
}

export function assignSupportCase(caseId: string, assigneeId: string | null) {
  return writeRpc('support_case_assign', { p_case_id: caseId, p_assignee_id: assigneeId })
}

export function escalateSupportCase(caseId: string, reason: string) {
  return writeRpc('support_case_escalate', { p_case_id: caseId, p_reason: reason })
}

export function advanceSupportStage(caseId: string, stageKey: string, approve = false, note?: string) {
  return writeRpc<{ ok: boolean; approval_required?: boolean; stage_key?: string; next_stage?: string; message?: string }>(
    'support_case_advance_stage',
    { p_case_id: caseId, p_stage_key: stageKey, p_approve: approve, p_note: note ?? null },
  )
}

export function linkSupportCase(caseId: string, entityType: string, entityId: string) {
  return writeRpc('support_case_link', {
    p_case_id: caseId,
    p_entity_type: entityType,
    p_entity_id: entityId,
  })
}

export function createSupportTask(caseId: string, title?: string, assigneeId?: string | null, dueDate?: string | null) {
  return writeRpc<{ ok: boolean; task_id: string; title: string }>('support_case_create_task', {
    p_case_id: caseId,
    p_title: title ?? null,
    p_assignee_id: assigneeId ?? null,
    p_due_date: dueDate ?? null,
  })
}

export function applySupportSuggestion(suggestionId: string) {
  return writeRpc<{ ok: boolean; applied?: string; approval_required?: boolean; message?: string }>(
    'support_apply_suggestion',
    { p_suggestion_id: suggestionId },
  )
}

export function dismissSupportSuggestion(suggestionId: string) {
  return writeRpc('support_dismiss_suggestion', { p_suggestion_id: suggestionId })
}

export function upsertSupportStatus(
  businessId: string,
  statusKey: string,
  label: string,
  sortOrder: number,
  category: SupportStatusCategory,
  isTerminal: boolean,
  isDefault: boolean,
) {
  return writeRpc('support_upsert_status', {
    p_business_id: businessId,
    p_status_key: statusKey,
    p_label: label,
    p_sort_order: sortOrder,
    p_category: category,
    p_is_terminal: isTerminal,
    p_is_default: isDefault,
  })
}

export function deleteSupportStatus(businessId: string, statusKey: string) {
  return writeRpc('support_delete_status', { p_business_id: businessId, p_status_key: statusKey })
}

export function upsertSupportPriority(
  businessId: string,
  priorityKey: string,
  label: string,
  weight: number,
  isDefault: boolean,
) {
  return writeRpc('support_upsert_priority', {
    p_business_id: businessId,
    p_priority_key: priorityKey,
    p_label: label,
    p_weight: weight,
    p_is_default: isDefault,
  })
}

export function upsertSupportSlaPolicy(
  businessId: string,
  name: string,
  priorityKey: string | null,
  firstResponseMinutes: number,
  resolutionMinutes: number,
  isDefault: boolean,
) {
  return writeRpc('support_upsert_sla_policy', {
    p_business_id: businessId,
    p_name: name,
    p_priority_key: priorityKey,
    p_first_response_minutes: firstResponseMinutes,
    p_resolution_minutes: resolutionMinutes,
    p_is_default: isDefault,
  })
}

export function upsertSupportJourneyStage(
  businessId: string,
  stageKey: string,
  label: string,
  sortOrder: number,
  ownerRole: string,
  requiresApproval: boolean,
  isTerminal: boolean,
) {
  return writeRpc('support_upsert_journey_stage', {
    p_business_id: businessId,
    p_stage_key: stageKey,
    p_label: label,
    p_sort_order: sortOrder,
    p_owner_role: ownerRole,
    p_requires_approval: requiresApproval,
    p_is_terminal: isTerminal,
  })
}

export async function sendSupportReply(
  caseId: string,
  content: string,
  isInternal: boolean,
  actor: { id: string; name: string },
): Promise<MutationResult<SupportReply>> {
  try {
    const { data, error } = await supabase
      .from('ticket_replies')
      .insert({
        ticket_id: caseId,
        sender_type: 'staff',
        sender_id: actor.id,
        sender_name: actor.name,
        content,
        is_internal: isInternal,
      })
      .select()
      .single()
    if (error) return { ok: false, error: error.message }
    return { ok: true, data: data as SupportReply }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'The reply could not be saved.' }
  }
}

export async function setSupportSatisfaction(caseId: string, rating: number | null): Promise<MutationResult> {
  try {
    const { error } = await supabase
      .from('tickets')
      .update({ satisfaction_rating: rating })
      .eq('id', caseId)
    if (error) return { ok: false, error: error.message }
    return { ok: true }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'The rating could not be saved.' }
  }
}

export async function fetchSupportStaff(businessId: string): Promise<SupportStaffOption[]> {
  try {
    const { data, error } = await supabase
      .from('staff')
      .select('id, full_name, name, email, role, active')
      .eq('business_id', businessId)
      .order('full_name', { ascending: true })
    if (error) return []
    return (data ?? [])
      .filter((row: { active: boolean | null }) => row.active !== false)
      .map((row: { id: string; full_name: string | null; name: string; email: string | null; role: string }) => ({
        id: row.id,
        name: row.full_name ?? row.name,
        email: row.email,
        role: row.role,
      }))
  } catch {
    return []
  }
}

export async function searchSupportContacts(businessId: string, query: string): Promise<SupportContactOption[]> {
  try {
    let request = supabase
      .from('contacts')
      .select('id, name, email, company')
      .eq('business_id', businessId)
      .order('name', { ascending: true })
      .limit(12)
    if (query.trim()) request = request.ilike('name', `%${query.trim()}%`)
    const { data, error } = await request
    if (error) return []
    return (data ?? []) as SupportContactOption[]
  } catch {
    return []
  }
}
