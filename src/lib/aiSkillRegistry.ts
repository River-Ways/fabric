import { supabase } from './supabase'

export interface AiSkillDefinition {
  id: string
  business_id: string
  slug: string
  name: string
  description: string
  objective: string
  input_schema: Record<string, unknown>
  output_schema: Record<string, unknown>
  allowed_tools: string[]
  risk_class: 'low' | 'medium' | 'high' | 'critical'
  verification_rule: string
  approval_required: boolean
  is_active: boolean
  version: number
}

export async function listBusinessSkills(businessId: string): Promise<AiSkillDefinition[]> {
  const { data, error } = await supabase
    .from('ai_skill_definitions')
    .select('*')
    .eq('business_id', businessId)
    .eq('is_active', true)
    .order('name', { ascending: true })

  if (error) throw error
  return (data ?? []) as AiSkillDefinition[]
}

export async function getBusinessSkill(
  businessId: string,
  slug: string,
): Promise<AiSkillDefinition | null> {
  const { data, error } = await supabase
    .from('ai_skill_definitions')
    .select('*')
    .eq('business_id', businessId)
    .eq('slug', slug)
    .eq('is_active', true)
    .order('version', { ascending: false })
    .limit(1)
    .maybeSingle()

  if (error) throw error
  return data as AiSkillDefinition | null
}
