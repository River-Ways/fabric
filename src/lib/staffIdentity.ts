import { getInitials } from './images'

export interface StaffIdentity {
  id: string
  user_id?: string | null
  business_id?: string | null
  full_name?: string | null
  name?: string | null
  email?: string | null
  avatar_url?: string | null
  role?: string | null
  job_title?: string | null
}

export function getStaffDisplayName(staff: StaffIdentity | null | undefined): string {
  return staff?.full_name?.trim() || staff?.name?.trim() || staff?.email?.trim() || 'Team member'
}

export function getStaffInitials(staff: StaffIdentity | null | undefined): string {
  return getInitials(getStaffDisplayName(staff))
}

export function getStaffAvatar(staff: StaffIdentity | null | undefined): string | null {
  const value = staff?.avatar_url?.trim()
  return value || null
}

/**
 * Canonical fields for person/member selectors. Consumers may append fields,
 * but should not create competing identity shapes for staff.
 */
export const STAFF_IDENTITY_SELECT =
  'id,user_id,business_id,full_name,name,email,avatar_url,role,job_title' as const
