import { supabase } from './supabase'

export type RiverwaysAdminOverview = {
  generated_at: string
  database: { status: string }
  integrity: {
    rules: number
    findings: number
    open_findings: number
    repairs: number
  }
  dependencies: {
    total: number
    healthy: number
    unhealthy: number
  }
}

export async function isRiverwaysAdmin(): Promise<boolean> {
  const { data, error } = await supabase.rpc('is_riverways_admin')
  if (error) return false
  return data === true
}

export async function getRiverwaysAdminOverview(): Promise<RiverwaysAdminOverview> {
  const { data, error } = await supabase.rpc('riverways_admin_overview')
  if (error) throw error
  return data as RiverwaysAdminOverview
}

export type RiverwaysAdminAccessStatus = { is_admin_member: boolean; mfa_required: boolean; aal: string | null }
export async function getRiverwaysAdminAccessStatus(): Promise<RiverwaysAdminAccessStatus> {
  const { data, error } = await supabase.rpc('riverways_admin_access_status')
  if (error) throw error
  return data as RiverwaysAdminAccessStatus
}
