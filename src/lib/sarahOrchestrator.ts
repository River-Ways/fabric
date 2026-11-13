import { supabase } from './supabase'
import { inferSarahActionIntent, type SarahActionIntent } from './sarahActionIntent'

export type SarahPlanNode = { id:string; objective:string; inputs:string[]; output:string; risk:'low'|'medium'|'high'|'critical'; requiresApproval:boolean; dependsOn:string[]; verification:string }
export type SarahPlan = { runId:string; mode:'answer'|'investigate'|'execute'|'support'; objective:string; nodes:SarahPlanNode[]; approvalRequired:boolean; policy:string }
export type SarahExecutionAction = { type:'create_task'; title:string; description?:string; assigned_to?:string; due_date?:string; priority?:string } | { type:'send_notification'; user_id:string; title:string; message:string } | { type:'update_deal'; deal_id:string; stage?:string; notes?:string }
export type SarahApprovalResult = { runId:string; status:string; approverId?:string; intent?:SarahActionIntent; expiresAt?:string }

export async function createSarahPlan(businessId: string, question: string, permissions: string[] = []): Promise<SarahPlan> {
  if (!businessId) throw new Error('A verified business workspace is required.')
  const { data, error } = await supabase.functions.invoke('sarah-plan', {
    body: { business_id: businessId, question, permissions },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.plan) throw new Error('Sarah returned no plan.')
  return data.plan as SarahPlan
}

export function getSarahActionIntent(question: string, action: SarahExecutionAction): SarahActionIntent {
  return inferSarahActionIntent(question, action.type)
}

export async function requestSarahApproval(
  businessId: string,
  question: string,
  nodeId: string,
  action: SarahExecutionAction,
  intent: SarahActionIntent,
): Promise<SarahApprovalResult> {
  if (!businessId) throw new Error('A verified business workspace is required.')
  const { data, error } = await supabase.functions.invoke('sarah-approval', {
    body: { operation: 'request', business_id: businessId, question, node_id: nodeId, action, intent },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function approveSarahAction(businessId: string, runId: string): Promise<SarahApprovalResult> {
  if (!businessId) throw new Error('A verified business workspace is required.')
  const { data, error } = await supabase.functions.invoke('sarah-approval', {
    body: { operation: 'approve', business_id: businessId, run_id: runId },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function rejectSarahAction(businessId: string, runId: string, reason?: string): Promise<SarahApprovalResult> {
  if (!businessId) throw new Error('A verified business workspace is required.')
  const { data, error } = await supabase.functions.invoke('sarah-approval', {
    body: { operation: 'reject', business_id: businessId, run_id: runId, reason },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  return data as SarahApprovalResult
}

export async function executeSarahPlanNode(
  businessId: string,
  question: string,
  nodeId: string,
  action: SarahExecutionAction,
  runId?: string,
) {
  if (!businessId) throw new Error('A verified business workspace is required.')
  const { data, error } = await supabase.functions.invoke('sarah-execute', {
    body: { business_id: businessId, question, node_id: nodeId, action, run_id: runId },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.result) throw new Error('Sarah returned no execution result.')
  return data.result as { nodeId: string; status: string; actionType?: string; evidence: string[]; error?: string; runId?: string }
}
