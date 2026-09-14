// B14 attribution capture — first hop of the discovery → revenue loop.
// Public discovery visits retain first-touch provenance so later signup/payment
// attribution can distinguish acquisition sources without blocking the user.

import { parseAttribution } from './discoveryIntel'

const KEY = 'avenize_attribution'
const SCHEMA_VERSION = 2

export interface StoredAttribution {
  schemaVersion: number
  source: string | null
  medium: string | null
  campaign: string | null
  landingPath: string | null
  referrer: string | null
  capturedAt: string
}

/** Capture first-touch provenance; never replace a richer existing touch with a weaker one. */
export function captureAttribution(): void {
  try {
    if (typeof window === 'undefined') return
    const parsed = parseAttribution(window.location.href, document.referrer || null)
    const existing = getStoredAttribution()

    // Preserve the first meaningful acquisition touch. A later internal navigation
    // must not turn an attributed visit into "direct" or overwrite its campaign.
    if (existing?.source || existing?.campaign) return
    if (!parsed.source && !parsed.campaign && !parsed.referrer) return

    const stored: StoredAttribution = {
      schemaVersion: SCHEMA_VERSION,
      ...parsed,
      capturedAt: new Date().toISOString(),
    }
    localStorage.setItem(KEY, JSON.stringify(stored))
  } catch {
    /* storage unavailable — attribution is advisory */
  }
}

export function getStoredAttribution(): StoredAttribution | null {
  try {
    if (typeof window === 'undefined') return null
    const raw = localStorage.getItem(KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<StoredAttribution>
    if (!parsed || typeof parsed !== 'object') return null
    return {
      schemaVersion: typeof parsed.schemaVersion === 'number' ? parsed.schemaVersion : 1,
      source: typeof parsed.source === 'string' ? parsed.source : null,
      medium: typeof parsed.medium === 'string' ? parsed.medium : null,
      campaign: typeof parsed.campaign === 'string' ? parsed.campaign : null,
      landingPath: typeof parsed.landingPath === 'string' ? parsed.landingPath : null,
      referrer: typeof parsed.referrer === 'string' ? parsed.referrer : null,
      capturedAt: typeof parsed.capturedAt === 'string' ? parsed.capturedAt : '',
    }
  } catch {
    return null
  }
}

export function clearStoredAttribution(): void {
  try {
    if (typeof window === 'undefined') return
    localStorage.removeItem(KEY)
  } catch {
    /* ignore */
  }
}
