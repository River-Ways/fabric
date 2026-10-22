// ============================================
// PENDING INVITE RECOVERY
// ============================================
// An invited teammate signs up from /join/:token. Supabase returns no session
// until they open the confirmation email, so Join.tsx parks the invite token and
// waits. When they open the link the browser may be a different tab or a fresh
// one — sessionStorage is per-tab and would be empty, so this record has to live
// in localStorage.
//
// Safety rules:
//   1. The token is single-use and expires, and it is not sufficient on its own:
//      accept_invite() independently requires an authenticated JWT whose email
//      matches the invited address. A stolen token cannot be redeemed without
//      also authenticating as the invited user.
//   2. Versioned and expiring. A stale token must not resurface days later.
//   3. This record NEVER grants access. Membership and routing authority stay
//      with AuthContext; accepting the invite still goes through the canonical
//      accept_invite() RPC.
// ============================================

const STORAGE_KEY = 'avenize_pending_invite'
const RECORD_VERSION = 2
// Supabase confirmation links expire well inside this window; the invite's own
// expires_at is enforced server-side by accept_invite().
const TTL_MS = 24 * 60 * 60 * 1000

export interface PendingInvite {
  token: string
  businessName: string
  role: string
  recordedAt: number
}

interface StoredRecord extends PendingInvite {
  v: number
}

function getStorage(): Storage | null {
  try {
    return typeof window === 'undefined' ? null : window.localStorage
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
    typeof record.token === 'string' &&
    record.token.length > 0 &&
    typeof record.businessName === 'string' &&
    typeof record.role === 'string' &&
    typeof record.recordedAt === 'number' &&
    Number.isFinite(record.recordedAt)
  )
}

function discard(storage: Storage): void {
  try {
    storage.removeItem(STORAGE_KEY)
  } catch {
    /* best effort */
  }
}

/** Park an invite token while the invited teammate confirms their email. */
export function rememberPendingInvite(
  input: { token: string; businessName?: string; role?: string },
  now: number = Date.now(),
): void {
  const storage = getStorage()
  if (!storage) return
  const token = input.token.trim()
  if (!token) return

  try {
    // Built field by field so an unexpected caller property cannot ride along.
    const record: StoredRecord = {
      v: RECORD_VERSION,
      token,
      businessName: (input.businessName ?? '').trim(),
      role: (input.role ?? '').trim(),
      recordedAt: now,
    }
    storage.setItem(STORAGE_KEY, JSON.stringify(record))
  } catch {
    /* best effort — recovery is a convenience, never a gate */
  }
}

/** Read a live record, or null when absent, corrupt, foreign-version or expired. */
export function readPendingInvite(now: number = Date.now()): PendingInvite | null {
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
  return {
    token: parsed.token,
    businessName: parsed.businessName,
    role: parsed.role,
    recordedAt: parsed.recordedAt,
  }
}

/** Drop the record: after acceptance, on a terminal rejection, or on cancel. */
export function clearPendingInvite(): void {
  const storage = getStorage()
  if (!storage) return
  discard(storage)
}

export const PENDING_INVITE_TTL_MS = TTL_MS
