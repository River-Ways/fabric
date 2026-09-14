// B14 attribution capture — the first hop of the discovery → revenue loop.
// Public-surface visits keep both the first discovery source and the latest
// campaign touch so signup/revenue analysis can distinguish acquisition from
// re-engagement. Best-effort: attribution never blocks the product journey.

import { parseAttribution } from './discoveryIntel'

const KEY = 'avenize_attribution'

export interface StoredAttributionTouch {
  source: string | null
  medium: string | null
  campaign: string | null
  landingPath: string | null
  referrer: string | null
  capturedAt: string
}

export interface StoredAttribution {
  firstTouch: StoredAttributionTouch
  lastTouch: StoredAttributionTouch
}

function captureTouch(): StoredAttributionTouch | null {
  if (typeof window === 'undefined') return null
  const parsed = parseAttribution(window.location.href, document.referrer || null)
  if (!parsed.source && !parsed.campaign && !parsed.referrer) return null
  return { ...parsed, capturedAt: new Date().toISOString() }
}

/** Capture provenance on a public surface (landing/pricing/signup mount). */
export function captureAttribution(): void {
  try {
    const touch = captureTouch()
    if (!touch) return

    const existing = getStoredAttribution()
    const stored: StoredAttribution = existing
      ? { firstTouch: existing.firstTouch, lastTouch: touch }
      : { firstTouch: touch, lastTouch: touch }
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
    // Backward compatibility with the pre first/last-touch shape.
    if (parsed.firstTouch && parsed.lastTouch) return parsed as StoredAttribution
    const legacy: StoredAttributionTouch = {
      source: parsed.source ?? null,
      medium: parsed.medium ?? null,
      campaign: parsed.campaign ?? null,
      landingPath: parsed.landingPath ?? null,
      referrer: parsed.referrer ?? null,
      capturedAt: parsed.capturedAt ?? new Date().toISOString(),
    }
    return { firstTouch: legacy, lastTouch: legacy }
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
