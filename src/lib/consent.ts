/**
 * Consent state — the single source of truth for what the visitor has allowed.
 *
 * Previously the banner wrote an ad-hoc object to `localStorage` and pushed a
 * partial `gtag('consent','update')`, which left three defects:
 *   1. `ad_user_data` / `ad_personalization` were never updated, so the four
 *      Google Consent Mode signals could disagree with what the user chose.
 *   2. Consent was never revocable — the banner only rendered when no record
 *      existed, so once accepted there was no way back to the settings.
 *   3. The record carried no version, so a change to the categories could not
 *      be detected and re-asked.
 *
 * This module owns the record shape, the version, and the mapping onto the
 * Consent Mode signals. It is dependency-free and safe to import anywhere.
 */

/** Bump when the category set changes — stored records with an older version are re-asked. */
export const CONSENT_VERSION = 2

export const CONSENT_STORAGE_KEY = 'avenize_consent'

export interface ConsentChoices {
  /** Required for the product to function. Never optional. */
  essential: true
  /** Product functionality that remembers preferences (theme, last workspace). */
  functional: boolean
  /** Aggregate product analytics (GA4). */
  analytics: boolean
  /** Campaign measurement and advertising delivery. */
  marketing: boolean
  /** Personalised advertising — a distinct opt-in from marketing, as GDPR/ePrivacy require. */
  personalizedAdvertising: boolean
}

export interface ConsentRecord extends ConsentChoices {
  version: number
  /** When the choice was made (ISO). */
  decidedAt: string
  /** When the choice was last changed, when it differs from decidedAt. */
  updatedAt: string
}

export const DENY_ALL: ConsentChoices = {
  essential: true,
  functional: false,
  analytics: false,
  marketing: false,
  personalizedAdvertising: false,
}

export const ACCEPT_ALL: ConsentChoices = {
  essential: true,
  functional: true,
  analytics: true,
  marketing: true,
  personalizedAdvertising: true,
}

/** The consent-mode signals GA4 understands, derived from one choice set. */
export interface ConsentModeSignals {
  analytics_storage: 'granted' | 'denied'
  ad_storage: 'granted' | 'denied'
  ad_user_data: 'granted' | 'denied'
  ad_personalization: 'granted' | 'denied'
  functionality_storage: 'granted' | 'denied'
  personalization_storage: 'granted' | 'denied'
}

/**
 * Map the choices onto Google Consent Mode.
 *
 * `ad_user_data` and `ad_personalization` follow personalised advertising
 * rather than marketing: sending user data for ad personalisation is the more
 * invasive of the two purposes, so it must not be inferred from a broader
 * marketing consent.
 *
 * `functionality_storage` and `personalization_storage` follow the functional
 * category. Every category the panel offers must map to a signal, otherwise a
 * visitor's choice about it would have no effect on what the tag is allowed to
 * do.
 */
export function toConsentMode(choices: ConsentChoices): ConsentModeSignals {
  return {
    analytics_storage: choices.analytics ? 'granted' : 'denied',
    ad_storage: choices.marketing ? 'granted' : 'denied',
    ad_user_data: choices.personalizedAdvertising ? 'granted' : 'denied',
    ad_personalization: choices.personalizedAdvertising ? 'granted' : 'denied',
    functionality_storage: choices.functional ? 'granted' : 'denied',
    personalization_storage: choices.functional ? 'granted' : 'denied',
  }
}

/** Whether any optional purpose was allowed. Used to decide if tracking may start. */
export function hasOptionalConsent(choices: ConsentChoices): boolean {
  return choices.functional || choices.analytics || choices.marketing || choices.personalizedAdvertising
}

function isChoices(value: unknown): value is ConsentChoices {
  if (!value || typeof value !== 'object') return false
  const v = value as Record<string, unknown>
  return (
    v.essential === true &&
    typeof v.functional === 'boolean' &&
    typeof v.analytics === 'boolean' &&
    typeof v.marketing === 'boolean' &&
    typeof v.personalizedAdvertising === 'boolean'
  )
}

/**
 * Read the stored decision.
 *
 * Returns `null` when nothing valid is stored, which is what the banner keys
 * off to decide whether the visitor still needs to be asked. A record from an
 * older `CONSENT_VERSION` is also treated as absent so a category change
 * re-prompts rather than silently inheriting stale permission.
 */
export function readConsent(): ConsentRecord | null {
  if (typeof window === 'undefined') return null
  try {
    const raw = window.localStorage.getItem(CONSENT_STORAGE_KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Record<string, unknown>
    if (parsed.version !== CONSENT_VERSION || !isChoices(parsed)) return null
    const now = new Date().toISOString()
    return {
      essential: true,
      functional: parsed.functional,
      analytics: parsed.analytics,
      marketing: parsed.marketing,
      personalizedAdvertising: parsed.personalizedAdvertising,
      version: CONSENT_VERSION,
      decidedAt: typeof parsed.decidedAt === 'string' ? parsed.decidedAt : now,
      updatedAt: typeof parsed.updatedAt === 'string' ? parsed.updatedAt : now,
    }
  } catch {
    return null
  }
}

/** Push the signals to gtag. No-op when the tag is absent (analytics is optional). */
export function applyConsentMode(choices: ConsentChoices): void {
  if (typeof window === 'undefined') return
  const gtag = (window as { gtag?: (...args: unknown[]) => void }).gtag
  if (typeof gtag !== 'function') return
  try {
    gtag('consent', 'update', toConsentMode(choices))
  } catch {
    /* consent signalling must never break the page */
  }
}

/**
 * Persist a decision and apply it. Always keeps `essential: true`, because the
 * product cannot run without it and offering the toggle would be dishonest.
 */
export function writeConsent(choices: ConsentChoices): ConsentRecord {
  const now = new Date().toISOString()
  const existing = readConsent()
  const record: ConsentRecord = {
    ...choices,
    essential: true,
    version: CONSENT_VERSION,
    decidedAt: existing?.decidedAt ?? now,
    updatedAt: now,
  }
  if (typeof window !== 'undefined') {
    try {
      window.localStorage.setItem(CONSENT_STORAGE_KEY, JSON.stringify(record))
    } catch {
      /* private mode — the in-memory choice still applies for this session */
    }
  }
  applyConsentMode(record)
  return record
}

/** Revoke everything optional. The user-facing "withdraw consent" action. */
export function revokeAllConsent(): ConsentRecord {
  return writeConsent(DENY_ALL)
}
