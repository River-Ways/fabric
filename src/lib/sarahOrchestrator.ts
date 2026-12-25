import { supabase } from './supabase'
import { inferSarahActionIntent, type SarahActionIntent } from './sarahActionIntent'

export type SarahRisk = 'low' | 'medium' | 'high' | 'critical'
export type SarahPlanNode = {
  id: string
  objective: string
  inputs: string[]
  output: string
  risk: SarahRisk
  requiresApproval: boolean
  dependsOn: string[]
  verification: string
  specialist?: string
  action?: boolean
}
export type SarahPlan = {
  runId: string
  businessId: string
  mode: 'answer' | 'investigate' | 'execute' | 'support'
  objective: string
  specialist?: string
  nodes: SarahPlanNode[]
  approvalRequired: boolean
  policy: string
  skill?: { slug: string; objective: string; risk: SarahRisk; approvalRequired: boolean; verification: string; allowedTools: string[] }
  memoryContext?: string[]
}
export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assigned_to?: string; due_date?: string; priority?: 'low' | 'medium' | 'high' | 'urgent' }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: 'prospect' | 'qualified' | 'proposal' | 'negotiation' | 'won' | 'lost' | 'hot' | 'active'; notes?: string }
export type SarahApprovalResult = { runId: string; status: string; approverId?: string; intent?: SarahActionIntent; expiresAt?: string }
export type SarahExecutionEvidence = { kind: string; action: string; record_id: string | null; summary: string }
export type SarahExecutionResult = { nodeId: string; status: string; actionType?: string; evidence: SarahExecutionEvidence[]; error?: string; runId?: string }

export async function createSarahPlan(question: string, businessId: string, permissions: string[] = []): Promise<SarahPlan> {
  const { data, error } = await supabase.functions.invoke('sarah-plan', { body: { business_id: businessId, question, permissions } })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.plan) throw new Error('Sarah returned no plan.')
  return data.plan as SarahPlan
}

export function getSarahActionIntent(question: string, action: SarahExecutionAction): SarahActionIntent {
  return inferSarahActionIntent(question, action.type)
}

export async function requestSarahApproval(question: string, nodeId: string, action: SarahExecutionAction, businessId: string): Promise<SarahApprovalResult> {
  const { data, error } = await supabase.functions.invoke('sarah-approval', {
    body: { operation: 'request', business_id: businessId, question, node_id: nodeId, action },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function approveSarahAction(runId: string): Promise<SarahApprovalResult> {
  const { data, error } = await supabase.functions.invoke('sarah-approval', { body: { operation: 'approve', run_id: runId } })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function rejectSarahAction(runId: string, reason?: string): Promise<SarahApprovalResult> {
  const { data, error } = await supabase.functions.invoke('sarah-approval', { body: { operation: 'reject', run_id: runId, reason } })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function executeSarahPlanNode(question: string, nodeId: string, action: SarahExecutionAction, businessId: string, runId?: string): Promise<SarahExecutionResult> {
  const { data, error } = await supabase.functions.invoke('sarah-execute', {
    body: { business_id: businessId, question, node_id: nodeId, action, run_id: runId },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.result) throw new Error('Sarah returned no execution result.')
  return data.result as SarahExecutionResult
}
