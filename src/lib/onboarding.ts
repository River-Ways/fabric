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

/** Queue a transactional welcome message after membership is authoritatively created.
 * Delivery is asynchronous and best-effort; the email ledger/recovery worker owns retries.
 */
export async function queueWorkspaceWelcomeEmail(input: {
  businessId: string
  recipient?: string | null
  name?: string | null
  businessName: string
}): Promise<void> {
  const recipient = input.recipient?.trim()
  if (!input.businessId || !recipient || !recipient.includes('@')) return

  try {
    const recipientName = input.name?.trim() || recipient.split('@')[0]
    const businessName = input.businessName.trim()
    const subject = `Welcome to Avenize, ${recipientName}`
    const { data: emailEventId, error } = await supabase.rpc('queue_email', {
      p_business_id: input.businessId,
      p_template: 'notification',
      p_recipient: recipient,
      p_data: {
        subject,
        message: `Hello ${recipientName}, your workspace for ${businessName} is ready. Open Avenize: https://app.avenize.com/app`,
      },
    })
    if (error || !emailEventId) {
      console.warn('Workspace was created, but its welcome email was not queued:', error || 'No email event was created')
    }
  } catch (queueFailure) {
    console.warn('Workspace was created, but its welcome email could not be queued:', queueFailure)
  }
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
  const businessName = input.businessName.trim()
  if (!businessName) {
    return { ok: false, reason: 'error', message: 'Please enter your business name.' }
  }

  try {
    const existingBusinessId = await resolveExistingMembership()
    if (existingBusinessId) {
      return { ok: false, reason: 'already_member', message: 'User already belongs to a business' }
    }
  
    const baseArgs = {
      p_business_name: businessName,
      p_industry: input.industry?.trim() || null,
      p_staff_name: input.staffName?.trim() || null,
    }
  
    let { data, error } = await supabase.rpc('create_business_and_owner', {
      ...baseArgs,
      p_job_title: input.jobTitle?.trim() || null,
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
    try {
      trackBusinessCreated()
      trackOnboardingComplete()
    } catch (trackingError) {
      console.warn('Business created, but onboarding analytics could not be recorded:', trackingError)
    }
    return { ok: true, businessId }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error || 'Unexpected onboarding failure')
    const code = error && typeof error === 'object' && 'code' in error
      ? String((error as { code?: unknown }).code ?? '')
      : undefined
    console.error('Unexpected create_business_and_owner failure:', error)
    return classifyRpcError(message, code)
  }

}
