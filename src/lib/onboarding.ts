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

export function extractBusinessId(data: unknown): string | null {
  const row = Array.isArray(data) ? data[0] : data
  if (typeof row === 'string') return row
  if (row && typeof row === 'object') {
    const id = (row as Record<string, unknown>).p_business_id ?? (row as Record<string, unknown>).business_id
    if (typeof id === 'string' && id) return id
  }
  return null
}

async function resolveExistingMembership(): Promise<string | null> {
  const { data, error } = await supabase.rpc('resolve_current_user_context')
  if (error) {
    console.warn('Could not preflight onboarding identity:', error)
    return null
  }

  const row = Array.isArray(data) ? data[0] : data
  return row?.business_id || null
}

/** Queue the welcome message through the canonical transactional email ledger.
 * Best-effort: email delivery must never roll back or block workspace creation.
 */
async function queueWelcomeEmail(businessId: string, input: BusinessCreationInput): Promise<void> {
  try {
    const { data: { user }, error: userError } = await supabase.auth.getUser()
    if (userError || !user?.id || !user.email) return

    const fallbackName = user.user_metadata?.full_name || user.user_metadata?.name || user.email.split('@')[0]
    const { data: eventId, error } = await supabase.rpc('queue_email', {
      p_business_id: businessId,
      p_template: 'welcome',
      p_recipient: user.email,
      p_data: {
        product_name: 'Avenize',
        name: input.staffName?.trim() || fallbackName,
        business_name: input.businessName.trim(),
        app_url: 'https://app.avenize.com/app',
      },
      p_user_id: user.id,
    })

    if (error) {
      console.warn('Welcome email could not be queued:', error.message)
    } else if (!eventId) {
      // The production template registry must contain an active welcome
      // template. A missing template is a configuration gap, not a reason
      // to undo a successfully created business.
      console.warn('Welcome email was not queued because the welcome template is not active.')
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
  const existingBusinessId = await resolveExistingMembership()
  if (existingBusinessId) {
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
  await queueWelcomeEmail(businessId, input)
  trackBusinessCreated()
  trackOnboardingComplete()
  return { ok: true, businessId }
}
