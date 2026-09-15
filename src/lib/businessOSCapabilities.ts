import { supabase } from './supabase'

export interface BusinessOSCapability {
  id: string
  domain_key: string
  component_key: string
  name: string
  description: string
  required: boolean
  canonical_route: string | null
  dependency_keys: string[]
  transaction_chain: string | null
  verification_level: string
}

/** Canonical platform contract for the Global Business OS surface. */
export async function fetchBusinessOSCapabilities(): Promise<BusinessOSCapability[]> {
  const { data, error } = await supabase
    .from('business_os_capabilities')
    .select('id,domain_key,component_key,name,description,required,canonical_route,dependency_keys,transaction_chain,verification_level')
    .eq('required', true)
    .order('domain_key')
    .order('name')
  if (error) throw error
  return (data ?? []) as BusinessOSCapability[]
}

export const BUSINESS_OS_DOMAINS = [
  'finance','people','sales','operations','procurement','inventory','marketing',
  'contracts','knowledge','governance','strategy','intelligence','automation',
  'ai','communications','platform',
] as const
