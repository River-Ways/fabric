// ============================================
// PENDING EMAIL-VERIFICATION RECOVERY
// ============================================
// After signup Supabase returns no session until the emailed link is opened. If
// the user refreshes, navigates away or opens the link in another tab, the form
// state that explained "we emailed you" is gone and the screen silently falls
// back to an empty form. This module remembers just enough to restore that
// explanation.
//
// Safety rules:
//   1. Only the address and the workspace name are stored. Never a password,
//      token, session, or any credential — asserted in the tests.
//   2. Session-scoped and expiring. A stale record must not resurface days later.
//   3. This record NEVER grants access. Membership and routing authority stay
//      with AuthContext; a record on its own proves nothing about verification.
// ============================================

const STORAGE_KEY = 'avenize_pending_verification'
const RECORD_VERSION = 1
const TTL_MS = 24 * 60 * 60 * 1000

export interface PendingVerification {
  email: string
  businessName: string
  recordedAt: number
}

interface StoredRecord extends PendingVerification {
  v: number
}

function getStorage(): Storage | null {
  try {
    return typeof window === 'undefined' ? null : window.sessionStorage
  } catch {
    // Safari private mode and some embedded webviews throw on access.
    return null
  }
}

function isStoredRecord(value: unknown): value is StoredRecord {
  if (!value || typeof value !== 'object') return false
  const record = value as Record<string, unknown>
  return (
    record.v === RECORD_VERSION &&
    typeof record.email === 'string' &&
    record.email.length > 0 &&
    typeof record.businessName === 'string' &&
    typeof record.recordedAt === 'number' &&
    Number.isFinite(record.recordedAt)
  )
}

/** Record that a confirmation email was sent. Never throws. */
export function rememberPendingVerification(
  input: { email: string; businessName: string },
  now: number = Date.now(),
): void {
  const storage = getStorage()
  if (!storage) return
  const email = input.email.trim()
  if (!email) return

  try {
    // Built field by field so an unexpected caller property cannot ride along.
    const record: StoredRecord = {
      v: RECORD_VERSION,
      email,
      businessName: input.businessName.trim(),
      recordedAt: now,
    }
    storage.setItem(STORAGE_KEY, JSON.stringify(record))
  } catch {
    /* best effort — recovery is a convenience, never a gate */
  }
}

/** Read a live record, or null when absent, corrupt, foreign-version or expired. */
export function readPendingVerification(now: number = Date.now()): PendingVerification | null {
  const storage = getStorage()
  if (!storage) return null

  let raw: string | null = null
  try {
    raw = storage.getItem(STORAGE_KEY)
  } catch {
    return null
  }
  if (!raw) return null

  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch {
    // Unparseable content can never become usable, so do not leave it behind.
    discard(storage)
    return null
  }

  if (!isStoredRecord(parsed)) {
    discard(storage)
    return null
  }
  if (now - parsed.recordedAt > TTL_MS) {
    discard(storage)
    return null
  }
  return { email: parsed.email, businessName: parsed.businessName, recordedAt: parsed.recordedAt }
}

function discard(storage: Storage): void {
  try {
    storage.removeItem(STORAGE_KEY)
  } catch {
    /* best effort */
  }
}

/** Drop the record: after recovery, on account switch, or on explicit cancel. */
export function clearPendingVerification(): void {
  const storage = getStorage()
  if (!storage) return
  try {
    storage.removeItem(STORAGE_KEY)
  } catch {
    /* best effort */
  }
}

export const PENDING_VERIFICATION_TTL_MS = TTL_MS
