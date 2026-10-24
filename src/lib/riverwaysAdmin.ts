import { supabase } from './supabase'

// Exact public.riverways_admin_overview() JSON contract from the live database.
// Never cast an unrelated/unauthorized response to a healthy platform overview.
export type RiverwaysAdminOverview = {
  authorized: true
  businesses: number
  staff: number
  integrations_ok: number
  integrations_total: number
  open_incidents: number
  recent_errors: unknown[] | null
}

function isOverview(value: unknown): value is RiverwaysAdminOverview {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false
  const record = value as Record<string, unknown>
  if (record.authorized !== true) return false
  const fields = ['businesses', 'staff', 'integrations_ok', 'integrations_total', 'open_incidents']
  if (!fields.every((key) => typeof record[key] === 'number' &&
    Number.isSafeInteger(record[key] as number) && (record[key] as number) >= 0)) return false
  if ((record.integrations_ok as number) > (record.integrations_total as number)) return false
  return record.recent_errors == null || Array.isArray(record.recent_errors)
}

export async function isRiverwaysAdmin(): Promise<boolean> {
  const { data, error } = await supabase.rpc('is_riverways_admin')
  if (error) throw error
  return data === true
}

export async function getRiverwaysAdminOverview(): Promise<RiverwaysAdminOverview> {
  const { data, error } = await supabase.rpc('riverways_admin_overview')
  if (error) throw error
  if (!isOverview(data)) throw new Error('Platform overview is unavailable or incomplete')
  return data
}
