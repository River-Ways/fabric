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

/** Ask Sarah for a bounded plan before a non-trivial workflow is executed. */
export async function createSarahPlan(question: string, permissions: string[] = []): Promise<SarahPlan> {
  const { data, error } = await supabase.functions.invoke('sarah-plan', {
    body: { question, permissions },
  })
  if (error) throw error
  if (data?.error) throw new Error(String(data.error))
  if (!data?.plan) throw new Error('Sarah returned no plan.')
  return data.plan as SarahPlan
}
