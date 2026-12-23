import { supabase } from './supabase'

// ============================================================================
// River Ways workforce + delegated command centre (Stage 2)
//
// Every function here is a thin wrapper. It holds NO authorization logic: the
// server decides, and a refusal comes back as `authorized: false` (reads) or a
// thrown 42501 (mutations). Caching is deliberately absent — a revoked or
// expired grant must stop working on the next call, not on the next page load.
// ============================================================================

export type PlatformScope = {
  scope_key: string
  category: string
  description: string
  owner_only: boolean
}

export type PlatformDepartment = {
  id: string
  key: string
  name: string
  description: string | null
  is_active: boolean
  head_employee_id: string | null
  head_email: string | null
  headcount: number
}

export type PlatformDirectoryEmployee = {
  id: string
  work_email: string
  full_name: string | null
  position: string | null
  department_id: string | null
  department_key: string | null
  department_name: string | null
  manager_id: string | null
  manager_email: string | null
  employment_status: 'invited' | 'active' | 'suspended' | 'offboarded'
  onboarding_status: 'pending' | 'in_progress' | 'complete'
  start_date: string | null
  offboarded_at: string | null
  has_identity: boolean
  live_scopes: string[]
  expired_grants: number
  open_assignments: number
  overdue_assignments: number
}

export type PlatformGrantHistory = {
  grant_id: string
  scope_key: string
  reason: string
  granted_at: string
  granted_by_email: string | null
  expires_at: string | null
  revoked_at: string | null
  state: 'live' | 'expired' | 'revoked'
}

export type PlatformAssignment = {
  id: string
  title: string
  description?: string | null
  status: PlatformAssignmentStatus
  priority: 'low' | 'medium' | 'high' | 'critical'
  due_at: string | null
  required_scope: string | null
  deliverable?: string | null
  completion_criteria?: string | null
  approval_required: boolean
  evidence?: string | null
  blocker_reason?: string | null
  department_key: string | null
  assignee_email?: string | null
  can_act?: boolean
  created_at: string
  updated_at?: string
}

export type PlatformAssignmentStatus =
  | 'assigned'
  | 'in_progress'
  | 'blocked'
  | 'submitted'
  | 'approved'
  | 'rejected'
  | 'cancelled'
  | 'closed'

export type PlatformWorkforceDirectory = {
  authorized: true
  departments: PlatformDepartment[]
  employees: PlatformDirectoryEmployee[]
  scopes: PlatformScope[]
  expiring_within_30d: Array<{
    grant_id: string
    employee_id: string
    employee_email: string
    scope_key: string
    expires_at: string
  }>
  awaiting_approval: Array<{
    id: string
    title: string
    assignee_email: string | null
    department_key: string | null
    submitted_at: string
    due_at: string | null
  }>
}

export type PlatformEmployeeDetail = {
  authorized: true
  found: boolean
  can_manage: boolean
  employee?: {
    id: string
    work_email: string
    full_name: string | null
    position: string | null
    department_id: string | null
    department_key: string | null
    department_name: string | null
    manager_id: string | null
    manager_email: string | null
    employment_status: string
    onboarding_status: string
    start_date: string | null
    suspended_at: string | null
    offboarded_at: string | null
    has_identity: boolean
    created_at: string
  }
  heads_departments: Array<{ id: string; key: string; name: string }>
  grants: PlatformGrantHistory[]
  assignments: PlatformAssignment[]
  audit: Array<{
    id: string
    occurred_at: string
    action: string
    actor_email: string | null
    target_type: string
    target_id: string | null
    reason: string
    outcome: 'success' | 'denied' | 'failed'
    before_values: Record<string, unknown> | null
    after_values: Record<string, unknown> | null
  }>
}

export type PlatformPanel = {
  key: 'workforce' | 'payments' | 'support' | 'operations' | 'security' | 'analytics' | 'audit'
  label: string
  scope: string
  can_write: boolean
}

export type PlatformWorkspace = {
  authorized: true
  is_owner: boolean
  me: {
    id: string
    work_email: string
    full_name: string | null
    position: string | null
    department_key: string | null
    department_name: string | null
    employment_status: string
    onboarding_status: string
  }
  scopes: Array<{
    grant_id: string
    scope_key: string
    reason: string
    granted_at: string
    granted_by_email: string | null
    expires_at: string | null
  }>
  heads_departments: Array<{ key: string; name: string }>
  panels: PlatformPanel[]
  my_assignments: PlatformAssignment[]
  department_work: Array<{
    id: string
    title: string
    status: PlatformAssignmentStatus
    priority: string
    due_at: string | null
    assignee_email: string | null
    department_key: string
    updated_at: string
  }>
  counts: { my_open: number; my_overdue: number; awaiting_my_approval: number }
}

/** Reads return `{ authorized: false }` server-side; the wrapper normalizes that to null. */
const DENIED = { authorized: false as const }

export async function fetchPlatformWorkforceDirectory(): Promise<PlatformWorkforceDirectory | null> {
  const { data, error } = await supabase.rpc('platform_workforce_directory')
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as PlatformWorkforceDirectory
}

export async function fetchPlatformEmployeeDetail(employeeId: string): Promise<PlatformEmployeeDetail | null> {
  const { data, error } = await supabase.rpc('platform_employee_detail', { p_employee_id: employeeId })
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as PlatformEmployeeDetail
}

export async function fetchPlatformWorkspace(): Promise<PlatformWorkspace | null> {
  const { data, error } = await supabase.rpc('platform_my_workspace')
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as PlatformWorkspace
}

export async function registerPlatformEmployee(input: {
  workEmail: string
  fullName?: string
  departmentKey?: string | null
  position?: string | null
  managerId?: string | null
  startDate?: string | null
}): Promise<string> {
  const { data, error } = await supabase.rpc('platform_register_employee', {
    p_work_email: input.workEmail,
    p_full_name: input.fullName ?? null,
    p_department_key: input.departmentKey ?? null,
    p_position: input.position ?? null,
    p_manager_id: input.managerId ?? null,
    p_start_date: input.startDate ?? null,
  })
  if (error) throw new Error(error.message)
  return data as string
}

export async function activatePlatformEmployee(employeeId: string, reason: string): Promise<void> {
  const { error } = await supabase.rpc('platform_activate_employee', {
    p_employee_id: employeeId,
    p_reason: reason,
  })
  if (error) throw new Error(error.message)
}

export async function suspendPlatformEmployee(employeeId: string, reason: string): Promise<void> {
  const { error } = await supabase.rpc('platform_suspend_employee', {
    p_employee_id: employeeId,
    p_reason: reason,
  })
  if (error) throw new Error(error.message)
}

export async function reinstatePlatformEmployee(employeeId: string, reason: string): Promise<void> {
  const { error } = await supabase.rpc('platform_reactivate_employee', {
    p_employee_id: employeeId,
    p_reason: reason,
  })
  if (error) throw new Error(error.message)
}

export async function offboardPlatformEmployee(employeeId: string, reason: string): Promise<void> {
  const { error } = await supabase.rpc('platform_offboard_employee', {
    p_employee_id: employeeId,
    p_reason: reason,
  })
  if (error) throw new Error(error.message)
}

export async function setPlatformEmployeeProfile(input: {
  employeeId: string
  departmentKey?: string | null
  position?: string | null
  managerId?: string | null
}): Promise<void> {
  const { error } = await supabase.rpc('platform_set_employee_profile', {
    p_employee_id: input.employeeId,
    p_department_key: input.departmentKey ?? null,
    p_position: input.position ?? null,
    p_manager_id: input.managerId ?? null,
  })
  if (error) throw new Error(error.message)
}

export async function upsertPlatformDepartment(input: {
  key: string
  name: string
  description?: string | null
  headEmployeeId?: string | null
  isActive?: boolean
}): Promise<string> {
  const { data, error } = await supabase.rpc('platform_department_upsert', {
    p_key: input.key,
    p_name: input.name,
    p_description: input.description ?? null,
    p_head_employee_id: input.headEmployeeId ?? null,
    p_is_active: input.isActive ?? true,
  })
  if (error) throw new Error(error.message)
  return data as string
}

export async function grantPlatformScope(input: {
  employeeId: string
  scopeKey: string
  reason: string
  expiresAt?: string | null
}): Promise<string> {
  const { data, error } = await supabase.rpc('platform_grant_scope', {
    p_employee_id: input.employeeId,
    p_scope_key: input.scopeKey,
    p_reason: input.reason,
    p_expires_at: input.expiresAt ?? null,
  })
  if (error) throw new Error(error.message)
  return data as string
}

export async function revokePlatformScope(grantId: string, reason: string): Promise<void> {
  const { error } = await supabase.rpc('platform_revoke_scope', {
    p_grant_id: grantId,
    p_reason: reason,
  })
  if (error) throw new Error(error.message)
}

export async function createPlatformAssignment(input: {
  title: string
  description?: string | null
  assigneeId?: string | null
  departmentKey?: string | null
  priority?: 'low' | 'medium' | 'high' | 'critical'
  dueAt?: string | null
  requiredScope?: string | null
  deliverable?: string | null
  completionCriteria?: string | null
  approvalRequired?: boolean
}): Promise<string> {
  const { data, error } = await supabase.rpc('platform_assignment_create', {
    p_title: input.title,
    p_description: input.description ?? null,
    p_assignee_id: input.assigneeId ?? null,
    p_department_key: input.departmentKey ?? null,
    p_priority: input.priority ?? 'medium',
    p_due_at: input.dueAt ?? null,
    p_required_scope: input.requiredScope ?? null,
    p_deliverable: input.deliverable ?? null,
    p_completion_criteria: input.completionCriteria ?? null,
    p_approval_required: input.approvalRequired ?? false,
  })
  if (error) throw new Error(error.message)
  return data as string
}

export async function updatePlatformAssignment(input: {
  assignmentId: string
  status: PlatformAssignmentStatus
  evidence?: string | null
  blockerReason?: string | null
}): Promise<void> {
  const { error } = await supabase.rpc('platform_assignment_update', {
    p_assignment_id: input.assignmentId,
    p_status: input.status,
    p_evidence: input.evidence ?? null,
    p_blocker_reason: input.blockerReason ?? null,
  })
  if (error) throw new Error(error.message)
}

// ---- delegated panels -----------------------------------------------------
// Each returns null when the server refuses, so a panel can render an honest
// "not available to you" state rather than an empty table that looks broken.

export type OperationsOverview = {
  authorized: true
  can_write: boolean
  incidents_open: Array<{
    id: string
    title: string
    severity: string
    status: string
    opened_at: string
    affected_business_count: number
    summary: string | null
  }>
  incidents_resolved_7d: number
  integrations: Array<{
    integration: string
    display_name: string
    status: string
    last_check_at: string | null
    consecutive_failures: number
    latency_ms: number | null
  }>
  background_failures_24h: number
  errors_24h: number
}

export type SecurityOverview = {
  authorized: true
  failed_signins_7d: number
  events_by_type_7d: Array<{ event_type: string; total: number }>
  denied_platform_actions_7d: Array<{ action: string; scope: string | null; total: number }>
  grants_expiring_30d: Array<{ employee_email: string; scope_key: string; expires_at: string }>
  employees_suspended: number
  grants_without_expiry: number
  recent_events: Array<{
    created_at: string
    event_type: string
    email: string | null
    success: boolean
    ip_address: string | null
  }>
}

export type AnalyticsOverview = {
  authorized: true
  businesses_total: number
  businesses_new_30d: number
  staff_active: number
  accounts_total: number
  accounts_new_30d: number
  module_adoption_30d: Array<{ module_key: string; events: number; businesses: number }>
  plan_mix: Array<{ plan: string; total: number }>
}

export type SupportOverview = {
  authorized: true
  can_write: boolean
  accounts: Array<{
    user_id: string
    email: string | null
    created_at: string
    last_sign_in_at: string | null
    account_type: string | null
    email_confirmed: boolean
    business_name: string | null
    business_id: string | null
  }>
  unconfirmed_30d: number
  accounts_without_business: number
}

async function panel<T>(rpc: string, args?: Record<string, unknown>): Promise<T | null> {
  const { data, error } = await supabase.rpc(rpc, args ?? {})
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as T
}

export const fetchOperationsOverview = () => panel<OperationsOverview>('platform_operations_overview')
export const fetchSecurityOverview = () => panel<SecurityOverview>('platform_security_overview')
export const fetchAnalyticsOverview = () => panel<AnalyticsOverview>('platform_analytics_overview')
export const fetchSupportOverview = (search?: string) =>
  panel<SupportOverview>('platform_support_overview', search ? { p_search: search } : {})

export { DENIED }

// ---- finance panel --------------------------------------------------------
// Reuses the scope-gated finance RPCs that already exist: nothing here decides
// authority, and `confirm` is refused server-side without payments.write.

export type PendingPaymentRequest = {
  reference: string
  business_id: string
  business_name: string
  plan_code: string
  billing_cycle: string
  amount_cents: number
  currency: string
  created_at: string
}

export type PendingPaymentRequests = {
  authorized: true
  requests: PendingPaymentRequest[]
}

export type PaymentCloseout = {
  authorized: true
  days: number
  generated_at: string
  buckets: Record<string, { count?: number; successful?: number; value?: number; successful_value?: number }>
}

export async function fetchPendingPaymentRequests(): Promise<PendingPaymentRequests | null> {
  const { data, error } = await supabase.rpc('pending_payment_requests')
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as PendingPaymentRequests
}

export async function confirmPlanPayment(reference: string): Promise<{ ok: boolean; error?: string }> {
  const { data, error } = await supabase.rpc('confirm_plan_payment', { p_reference: reference })
  if (error) throw new Error(error.message)
  return (data ?? { ok: false }) as { ok: boolean; error?: string }
}

export async function fetchPaymentCloseout(days = 30): Promise<PaymentCloseout | null> {
  const { data, error } = await supabase.rpc('payment_closeout_report', { p_days: days })
  if (error) throw new Error(error.message)
  if (!data || (data as { authorized?: boolean }).authorized !== true) return null
  return data as PaymentCloseout
}
