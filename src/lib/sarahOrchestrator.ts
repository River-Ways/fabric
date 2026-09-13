import { supabase } from './supabase'

export type SarahPlanNode = {
  id: string
  objective: string
  inputs: string[]
  output: string
  risk: 'low' | 'medium' | 'high' | 'critical'
  requiresApproval: boolean
  dependsOn: string[]
  verification: string
}

export type SarahPlan = {
  runId: string
  mode: 'answer' | 'investigate' | 'execute' | 'support'
  objective: string
  nodes: SarahPlanNode[]
  approvalRequired: boolean
  policy: string
}

export type SarahExecutionAction =
  | { type: 'create_task'; title: string; description?: string; assigned_to?: string; due_date?: string; priority?: string }
  | { type: 'send_notification'; user_id: string; title: string; message: string }
  | { type: 'update_deal'; deal_id: string; stage?: string; notes?: string }

export async function createSarahPlan(question: string, permissions: string[] = []): Promise<SarahPlan> {
  const { data, error } = await supabase.functions.invoke('sarah-plan', { body: { question, permissions } })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.plan) throw new Error('Sarah returned no plan.')
  return data.plan as SarahPlan
}

export async function executeSarahPlanNode(question: string, nodeId: string, action: SarahExecutionAction, approved = false) {
  const { data, error } = await supabase.functions.invoke('sarah-execute', {
    body: { question, node_id: nodeId, action, approved },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.result) throw new Error('Sarah returned no execution result.')
  return data.result as { nodeId: string; status: string; actionType?: string; evidence: string[]; error?: string }
}
