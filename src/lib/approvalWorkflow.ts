/**
 * Shared approval contracts and display labels.
 *
 * All approval mutations must go through the tenant-scoped, atomic
 * `public.decide_approval` RPC. Client-side table writes are deliberately
 * not part of this module.
 */

export type ApprovalType =
  | 'expense'
  | 'leave'
  | 'purchase_order'
  | 'invoice'
  | 'payment'
  | 'general'

export type ApprovalStatus = 'pending' | 'approved' | 'rejected' | 'escalated'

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
  created_at: string
  updated_at: string
}

export const APPROVAL_TYPE_LABELS: Record<ApprovalType, string> = {
  expense: 'Expense',
  leave: 'Leave Request',
  purchase_order: 'Purchase Order',
  invoice: 'Invoice',
  payment: 'Payment',
  general: 'General Request',
}

export const APPROVAL_STATUS_COLORS: Record<ApprovalStatus, { bg: string; text: string }> = {
  pending: { bg: 'bg-yellow-100', text: 'text-yellow-700' },
  approved: { bg: 'bg-emerald-100', text: 'text-emerald-700' },
  rejected: { bg: 'bg-red-100', text: 'text-red-700' },
  escalated: { bg: 'bg-blue-100', text: 'text-blue-700' },
}
