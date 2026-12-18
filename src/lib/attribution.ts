// B14 attribution capture — the first hop of the discovery → revenue loop.
// Public-surface visits keep both the first discovery source and the latest
// campaign touch so signup/revenue analysis can distinguish acquisition from
// re-engagement. Best-effort: attribution never blocks the product journey.

import { parseAttribution } from './discoveryIntel'

const KEY = 'avenize_attribution'
// Remove old persistent onboarding and invitation values. Current flows use
// tab-scoped context; bearer invitation tokens are never persisted.
const LEGACY_ONBOARDING_KEYS = [
  'avenize_pre_signup',
  'avenize_oauth_pending',
  'avenize_pending_business',
  'avenize_pending_invite',
] as const

if (typeof window !== 'undefined') {
  try {
    for (const key of LEGACY_ONBOARDING_KEYS) window.localStorage.removeItem(key)
  } catch {
    /* storage unavailable — security cleanup is best-effort */
  }
}

export interface StoredAttributionTouch {
  source: string | null
  medium: string | null
  campaign: string | null
  term: string | null
  content: string | null
  gclid: string | null
  fbclid: string | null
  ttclid: string | null
  msclkid: string | null
  landingPath: string | null
  referrer: string | null
  capturedAt: string
}

export interface StoredAttribution {
  firstTouch: StoredAttributionTouch
  lastTouch: StoredAttributionTouch
  // Backward-compatible aliases for consumers that read the latest touch flat.
  source: string | null
  medium: string | null
  campaign: string | null
  term: string | null
  content: string | null
  gclid: string | null
  fbclid: string | null
  ttclid: string | null
  msclkid: string | null
  landingPath: string | null
  referrer: string | null
}

function withLatestAliases(firstTouch: StoredAttributionTouch, lastTouch: StoredAttributionTouch): StoredAttribution {
  return {
    firstTouch,
    lastTouch,
    source: lastTouch.source,
    medium: lastTouch.medium,
    campaign: lastTouch.campaign,
    term: lastTouch.term,
    content: lastTouch.content,
    gclid: lastTouch.gclid,
    fbclid: lastTouch.fbclid,
    ttclid: lastTouch.ttclid,
    msclkid: lastTouch.msclkid,
    landingPath: lastTouch.landingPath,
    referrer: lastTouch.referrer,
  }
}

function captureTouch(): StoredAttributionTouch | null {
  if (typeof window === 'undefined') return null
  const parsed = parseAttribution(window.location.href, document.referrer || null)
  if (!parsed.source && !parsed.campaign && !parsed.referrer && !parsed.gclid && !parsed.fbclid && !parsed.ttclid && !parsed.msclkid) return null
  return { ...parsed, capturedAt: new Date().toISOString() }
}

/** Capture provenance on a public surface (landing/pricing/signup mount). */
export function captureAttribution(): void {
  try {
    const touch = captureTouch()
    if (!touch) return

    const existing = getStoredAttribution()
    const stored = existing
      ? withLatestAliases(existing.firstTouch, touch)
      : withLatestAliases(touch, touch)
    localStorage.setItem(KEY, JSON.stringify(stored))
  } catch {
    /* storage unavailable — attribution is advisory */
  }
}

export function getStoredAttribution(): StoredAttribution | null {
  try {
    const raw = localStorage.getItem(KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<StoredAttribution> & StoredAttributionTouch
    if (parsed.firstTouch && parsed.lastTouch) {
      const lastTouch = parsed.lastTouch
      return withLatestAliases(parsed.firstTouch, lastTouch)
    }

    const legacy: StoredAttributionTouch = {
      source: parsed.source ?? null,
      medium: parsed.medium ?? null,
      campaign: parsed.campaign ?? null,
      term: parsed.term ?? null,
      content: parsed.content ?? null,
      gclid: parsed.gclid ?? null,
      fbclid: parsed.fbclid ?? null,
      ttclid: parsed.ttclid ?? null,
      msclkid: parsed.msclkid ?? null,
      landingPath: parsed.landingPath ?? null,
      referrer: parsed.referrer ?? null,
      capturedAt: parsed.capturedAt ?? new Date().toISOString(),
    }
    return withLatestAliases(legacy, legacy)
  } catch {
    return null
  }
}

export function clearStoredAttribution(): void {
  try {
    localStorage.removeItem(KEY)
  } catch {
    /* ignore */
  }
}
