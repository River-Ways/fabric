import { supabase } from './supabase'

export interface AvenizeAgentDefinition {
  id: string
  agent_key: string
  display_name: string
  role: string
  owner: string
  skills: string[]
  allowed_tools: string[]
  business_scopes: string[]
  approval_policy: Record<string, unknown>
  evidence_policy: Record<string, unknown>
  outcome_policy: Record<string, unknown>
  status: 'configured' | 'active' | 'paused' | 'retired'
  version: number
}

export async function bootstrapAndListAgents(businessId: string): Promise<AvenizeAgentDefinition[]> {
  const { error: bootstrapError } = await supabase.rpc('bootstrap_default_ai_agents', { p_business_id: businessId })
  if (bootstrapError) throw bootstrapError
  const { data, error } = await supabase
    .from('ai_agent_definitions')
    .select('id,agent_key,display_name,role,owner,skills,allowed_tools,business_scopes,approval_policy,evidence_policy,outcome_policy,status,version')
    .eq('business_id', businessId)
    .order('agent_key')
  if (error) throw error
  return (data ?? []) as AvenizeAgentDefinition[]
}
