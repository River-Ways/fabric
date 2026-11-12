/**
 * AVENIZE APPROVAL WORKFLOW SYSTEM
 * Multi-level approval chains for business processes
 */

import { supabase } from './supabase'

export type ApprovalType = 
  | 'expense' 
  | 'leave' 
  | 'purchase_order' 
  | 'invoice' 
  | 'payment' 
  | 'general'

export type ApprovalStatus = 'pending' | 'approved' | 'rejected' | 'escalated'

export interface ApprovalRule {
  id: string
  business_id: string
  name: string
  type: ApprovalType
  min_amount?: number
  max_amount?: number
  required_approvers: ApproverLevel[]
  conditions?: ApprovalCondition[]
  active: boolean
  created_at: string
}

export interface ApproverLevel {
  level: number
  role: string // 'manager' | 'director' | 'owner'
  user_id?: string // specific user (optional)
  auto_approve_if?: { days?: number; amount_below?: number }
}

export interface ApprovalCondition {
  field: string
  operator: 'equals' | 'greater_than' | 'less_than' | 'contains'
  value: any
}

export interface ApprovalRequest {
  id: string
  business_id: string
  type: ApprovalType
  requester_id: string
  requester?: string
  entity_type: string
  entity_id: string
  entity_name: string
  amount?: number
  status: ApprovalStatus
  current_level: number
  total_steps?: number
  rule_id?: string
  metadata?: Record<string, any>
  created_at: string
  updated_at: string
}

export interface ApprovalDecision {
  id: string
  requisition_id: string
  approver_id: string
  approver?: { full_name: string }
  level: number
  decision: 'approved' | 'rejected' | 'escalated'
  comment?: string
  decided_at: string
}

// Default approval rules by type
export const DEFAULT_APPROVAL_RULES: Omit<ApprovalRule, 'id' | 'business_id' | 'created_at'>[] = [
  {
    name: 'Small Expense',
    type: 'expense',
    min_amount: 0,
    max_amount: 50000,
    required_approvers: [{ level: 1, role: 'manager' }],
    active: true,
  },
  {
    name: 'Medium Expense',
    type: 'expense',
    min_amount: 50000,
    max_amount: 200000,
    required_approvers: [
      { level: 1, role: 'manager' },
      { level: 2, role: 'owner' },
    ],
    active: true,
  },
  {
    name: 'Large Expense',
    type: 'expense',
    min_amount: 200000,
    max_amount: 999999999,
    required_approvers: [
      { level: 1, role: 'manager' },
      { level: 2, role: 'owner' },
    ],
    active: true,
  },
  {
    name: 'Leave Approval',
    type: 'leave',
    required_approvers: [{ level: 1, role: 'manager' }],
    active: true,
  },
  {
    name: 'Purchase Order',
    type: 'purchase_order',
    min_amount: 100000,
    required_approvers: [
      { level: 1, role: 'manager' },
      { level: 2, role: 'owner' },
    ],
    active: true,
  },
]

// Amount thresholds for escalation (in kobo - Naira)
export const APPROVAL_AMOUNTS = {
  low: 50000,      // Up to N50,000 - Manager only
  medium: 200000,  // N50,000 - N200,000 - Manager + Director
  high: 500000,    // N200,000 - N500,000 - Full chain
  critical: 999999999, // Above N500,000 - Owner only
}

// Get applicable approval rule
export async function getApprovalRule(
  businessId: string,
  type: ApprovalType,
  amount?: number
): Promise<ApprovalRule | null> {
  let query = supabase
    .from('approval_rules')
    .select('*')
    .eq('business_id', businessId)
    .eq('type', type)
    .eq('active', true)
    .order('min_amount', { ascending: false, nullsFirst: false })
    .order('created_at', { ascending: false })

  const { data, error } = await query
  
  if (error) throw error
  
  // Find first matching rule based on amount
  const rule = (data || []).find(r => {
    if (amount !== undefined) {
      // Match PostgreSQL's NULL semantics exactly. Zero is a real bound,
      // not an omitted threshold.
      const aboveMin = r.min_amount == null || amount >= r.min_amount
      const belowMax = r.max_amount == null || amount < r.max_amount
      return aboveMin && belowMax
    }
    return true
  })
  
  return rule || null
}

// Create approval request
export async function createApprovalRequest(
  businessId: string,
  requesterId: string,
  type: ApprovalType,
  entityType: string,
  entityId: string,
  entityName: string,
  amount?: number,
  metadata?: Record<string, any>
): Promise<ApprovalRequest> {
  // The canonical approvals table is the write model. The compatibility view
  // is read-only and deliberately cannot create or mutate requests.
  // Preserve the configured approval chain length so multi-level rules do not
  // silently collapse into a one-step approval.
  const rule = await getApprovalRule(businessId, type, amount)
  const configuredApprovers = rule?.required_approvers || []
  if (rule && !Array.isArray(configuredApprovers)) {
    throw new Error('The matching approval rule has an invalid approver configuration.')
  }
  if (rule && configuredApprovers.length === 0) {
    throw new Error('The matching approval rule has no configured approver steps.')
  }
  if (configuredApprovers.some((approver) => !approver.role?.trim() && !approver.user_id?.trim())) {
    throw new Error('Every approval step must identify an approver role or a specific user.')
  }
  // The database resolves an omitted/invalid level by array position. Mirror
  // that behavior, then reject gaps and duplicates rather than creating a
  // request that can become permanently unapprovable or skip a configured role.
  const configuredLevels = configuredApprovers.map((approver, index) => {
    const level = Number(approver.level)
    return Number.isInteger(level) && level > 0 ? level : index + 1
  })
  const orderedLevels = [...configuredLevels].sort((left, right) => left - right)
  if (orderedLevels.some((level, index) => level !== index + 1)) {
    throw new Error('Approval rule levels must be unique and sequential starting at 1.')
  }
  const totalSteps = configuredLevels.length > 0 ? configuredLevels.length : 1

  // The canonical approvals model currently stores the human-readable request
  // description, not arbitrary client metadata. Do not pretend metadata was
  // persisted; retain the argument for API compatibility until a typed,
  // tenant-scoped metadata field is introduced.
  void metadata
  const { data: created, error: createError } = await supabase
    .from('approvals')
    .insert({
      business_id: businessId,
      entity_type: entityType,
      entity_id: entityId,
      requester_id: requesterId,
      current_step: 1,
      total_steps: totalSteps,
      status: 'pending',
      amount: amount ?? null,
      description: entityName,
    })
    .select('id')
    .single()

  if (createError) throw createError

  const { data, error } = await supabase
    .from('approval_requests')
    .select('*, requester:staff(name, email)')
    .eq('id', created.id)
    .single()
  if (error) throw error
  return data as ApprovalRequest
}

// Get pending approvals visible to the current user. Database RLS resolves
// requester, configured approver authority, and owner/admin visibility.
export async function getPendingApprovals(
  businessId: string,
  _userRole: string,
  _userId: string
): Promise<ApprovalRequest[]> {
  const { data, error } = await supabase
    .from('approval_requests')
    .select('*, requester:staff(name, email)')
    .eq('business_id', businessId)
    .eq('status', 'pending')
    .order('created_at', { ascending: true })

  if (error) throw error
  return data || []
}

// Approve a request
export async function approveRequest(
  requestId: string,
  approverId: string,
  comment?: string
): Promise<ApprovalRequest> {
  // Keep the legacy signature for callers, but the database resolves the
  // acting staff identity from auth.uid(); a client-supplied ID is never trusted.
  void approverId
  const { data: request, error: requestError } = await supabase
    .from('approval_requests')
    .select('*')
    .eq('id', requestId)
    .single()
  if (requestError) throw requestError

  const { data, error } = await supabase.rpc('decide_approval_request', {
    p_approval_id: requestId,
    p_decision: 'approve',
    p_comment: comment?.trim() || null,
  })
  if (error) throw error
  const result = Array.isArray(data) ? data[0] : data
  if (!result?.decision_status) throw new Error('The approval decision was not confirmed by the server.')

  return {
    ...request,
    status: result.decision_status,
    current_level: result.current_level,
  } as ApprovalRequest
}

// Reject a request through the same atomic, authority-checked decision RPC.
export async function rejectRequest(
  requestId: string,
  approverId: string,
  comment: string
): Promise<ApprovalRequest> {
  void approverId
  const { data: request, error: requestError } = await supabase
    .from('approval_requests')
    .select('*')
    .eq('id', requestId)
    .single()
  if (requestError) throw requestError

  const { data, error } = await supabase.rpc('decide_approval_request', {
    p_approval_id: requestId,
    p_decision: 'reject',
    p_comment: comment.trim() || null,
  })
  if (error) throw error
  const result = Array.isArray(data) ? data[0] : data
  if (result?.decision_status !== 'rejected') throw new Error('The rejection was not confirmed by the server.')

  return {
    ...request,
    status: result.decision_status,
    current_level: result.current_level,
  } as ApprovalRequest
}

// Get approval history
export async function getApprovalHistory(
  businessId: string,
  options: { limit?: number; offset?: number } = {}
): Promise<ApprovalRequest[]> {
  const { data, error } = await supabase
    .from('approval_requests')
    .select('*, requester:staff(name), actions:approval_actions(*, approver:staff(name))')
    .eq('business_id', businessId)
    .in('status', ['approved', 'rejected'])
    .order('updated_at', { ascending: false })
    .limit(options.limit || 50)
    .range(options.offset || 0, (options.offset || 0) + (options.limit || 50) - 1)

  if (error) throw error
  return data || []
}

// Approval type labels
export const APPROVAL_TYPE_LABELS: Record<ApprovalType, string> = {
  expense: 'Expense',
  leave: 'Leave Request',
  purchase_order: 'Purchase Order',
  invoice: 'Invoice',
  payment: 'Payment',
  general: 'General Request',
}

// Status colors
export const APPROVAL_STATUS_COLORS: Record<ApprovalStatus, { bg: string; text: string }> = {
  pending: { bg: 'bg-yellow-100', text: 'text-yellow-700' },
  approved: { bg: 'bg-emerald-100', text: 'text-emerald-700' },
  rejected: { bg: 'bg-red-100', text: 'text-red-700' },
  escalated: { bg: 'bg-blue-100', text: 'text-blue-700' },
}
