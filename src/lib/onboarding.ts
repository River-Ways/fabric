// ============================================
// ONBOARDING RPC — canonical business-creation contract
// ============================================
// Single client for create_business_and_owner. Owns the wire-shape realities
// so Onboarding / Signup / AuthCallback never re-implement them.
//
// Important safety rule: business creation is NEVER attempted for an account
// that already has a business membership. This is checked before the creation
// RPC and is also enforced server-side by create_business_and_owner itself.
// ============================================

import { supabase } from './supabase'
import { getStoredAttribution, clearStoredAttribution } from './attribution'
import { trackBusinessCreated, trackOnboardingComplete } from './ga4'

export type BusinessCreationResult =
  | { ok: true; businessId: string }
  | { ok: false; reason: 'already_member' | 'unavailable' | 'error'; message: string }

export interface BusinessCreationInput {
  businessName: string
  industry?: string | null
  staffName?: string | null
  jobTitle?: string | null
}

function isFunctionMissing(message: string, code?: string): boolean {
  return code === 'PGRST202' || /could not find the function|no matches found/i.test(message)
}

function classifyRpcError(message: string, code?: string): BusinessCreationResult {
  if (/already belongs to a business|already.*business|already.*member/i.test(message)) {
    return { ok: false, reason: 'already_member', message }
  }
  if (isFunctionMissing(message, code)) {
    return { ok: false, reason: 'unavailable', message }
  }
  return { ok: false, reason: 'error', message }
}

/** A successful creation RPC must be followed by an authoritative membership. */
export function hasConfirmedBusinessMembership<T extends { business_id?: string | null }>(
  membership: T | null | undefined,
): membership is T & { business_id: string } {
  return typeof membership?.business_id === 'string' && membership.business_id.trim().length > 0
}

export function extractBusinessId(data: unknown): string | null {
  const row = Array.isArray(data) ? data[0] : data
  if (typeof row === 'string') return row
  if (row && typeof row === 'object') {
    const id = (row as Record<string, unknown>).p_business_id ?? (row as Record<string, unknown>).business_id
    if (typeof id === 'string' && id) return id
  }
  return null
}

export type MembershipPreflightResult =
  | { status: 'verified_empty' }
  | { status: 'already_member'; businessId: string }
  | { status: 'unavailable' }

/** A failed identity lookup is not evidence that the user has no workspace. */
export function classifyMembershipPreflight(data: unknown, error: unknown): MembershipPreflightResult {
  if (error) return { status: 'unavailable' }
  const row = Array.isArray(data) ? data[0] : data
  const businessId = row && typeof row === 'object'
    ? (row as Record<string, unknown>).business_id
    : null
  if (typeof businessId === 'string' && businessId.trim()) {
    return { status: 'already_member', businessId: businessId.trim() }
  }
  return { status: 'verified_empty' }
}

async function resolveExistingMembership(): Promise<MembershipPreflightResult> {
  // Match AuthContext's canonical identity resolver. Both the route gate and
  // the create-workspace preflight must make the same membership decision;
  // a parallel RPC with a different contract can otherwise classify an
  // existing member as a new account during onboarding.
  const { data, error } = await supabase.rpc('get_current_membership')
  const result = classifyMembershipPreflight(data, error)
  if (result.status === 'unavailable') {
    console.warn('Could not preflight onboarding identity:', error)
  }
  return result
}

/** Queue the welcome message through the canonical transactional email ledger.
 * Best-effort: email delivery must never roll back or block workspace creation.
 */
async function queueWelcomeEmail(businessId: string): Promise<void> {
  try {
    const { data, error } = await supabase.functions.invoke('queue-transactional-email', {
      body: {
        business_id: businessId,
        template: 'welcome',
      },
    })
    if (error || !data?.queued) {
      console.warn('Welcome email was not queued:', error?.message || data?.error || 'template or delivery configuration unavailable')
    }
  } catch (error) {
    console.warn('Welcome email queueing failed; workspace creation remains successful:', error)
  }
}

/** Persist the public discovery provenance captured before signup.
 * Best-effort: attribution must never block account/business creation.
 */
async function persistSignupAttribution(businessId: string): Promise<void> {
  const attribution = getStoredAttribution()
  if (!attribution) return

  try {
    const touches = [
      { ...attribution.firstTouch, touch_type: 'first' as const },
      { ...attribution.lastTouch, touch_type: 'last' as const },
    ]

    const rows = touches.map((touch) => ({
      business_id: businessId,
      source: touch.source,
      medium: touch.medium,
      campaign: touch.campaign,
      term: touch.term,
      content: touch.content,
      gclid: touch.gclid,
      fbclid: touch.fbclid,
      ttclid: touch.ttclid,
      msclkid: touch.msclkid,
      content_url: typeof window !== 'undefined' ? window.location.origin + (touch.landingPath || '/') : touch.landingPath,
      referrer: touch.referrer,
      landing_path: touch.landingPath,
      touch_type: touch.touch_type,
      entity_type: 'business',
      entity_id: businessId,
    }))

    const { error } = await supabase.from('discovery_referrals').insert(rows)
    if (error) {
      console.warn('Could not persist signup attribution:', error)
      return
    }
    clearStoredAttribution()
  } catch (error) {
    console.warn('Could not persist signup attribution:', error)
  }
}

export async function createBusinessAndOwner(input: BusinessCreationInput): Promise<BusinessCreationResult> {
  const membershipPreflight = await resolveExistingMembership()
  if (membershipPreflight.status === 'unavailable') {
    return {
      ok: false,
      reason: 'unavailable',
      message: 'We could not verify your existing workspace membership. Please retry before creating a workspace.',
    }
  }
  if (membershipPreflight.status === 'already_member') {
    return { ok: false, reason: 'already_member', message: 'User already belongs to a business' }
  }

  const baseArgs = {
    p_business_name: input.businessName,
    p_industry: input.industry ?? null,
    p_staff_name: input.staffName ?? null,
  }

  let { data, error } = await supabase.rpc('create_business_and_owner', {
    ...baseArgs,
    p_job_title: input.jobTitle ?? null,
  })

  if (error && isFunctionMissing(error.message, error.code)) {
    ;({ data, error } = await supabase.rpc('create_business_and_owner', baseArgs))
  }

  if (error) {
    console.error('create_business_and_owner RPC failed:', error)
    return classifyRpcError(error.message ?? '', error.code)
  }

  const businessId = extractBusinessId(data)
  if (!businessId) {
    console.error('create_business_and_owner returned an unexpected shape:', data)
    return { ok: false, reason: 'error', message: 'Business was created but its id could not be read. Please sign in again.' }
  }

  await persistSignupAttribution(businessId)
  void queueWelcomeEmail(businessId)
  trackBusinessCreated()
  trackOnboardingComplete()
  return { ok: true, businessId }
}
