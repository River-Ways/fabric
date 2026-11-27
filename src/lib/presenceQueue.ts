export type PresenceAction =
  | { id: string; kind: 'clock_in' | 'clock_out'; createdAt: string; payload: Record<string, unknown> }
  | { id: string; kind: 'start_visit' | 'complete_visit'; createdAt: string; payload: Record<string, unknown> }

export type PresenceQueueScope = Readonly<{
  businessId: string
  staffId: string
}>

export type PresenceActionKind = PresenceAction['kind']

const KEY_PREFIX = 'avenize:presence-queue:v2:'
const LEGACY_KEY = 'avenize:presence-queue:v1'

function queueKey(scope: PresenceQueueScope) {
  if (!scope.businessId || !scope.staffId) {
    throw new Error('PRESENCE_QUEUE_SCOPE_REQUIRED')
  }
  return KEY_PREFIX + encodeURIComponent(scope.businessId) + ':' + encodeURIComponent(scope.staffId)
}

function readQueue(scope: PresenceQueueScope): PresenceAction[] {
  try {
    const raw = localStorage.getItem(queueKey(scope))
    return raw ? JSON.parse(raw) : []
  } catch {
    return []
  }
}

function writeQueue(scope: PresenceQueueScope, queue: PresenceAction[]) {
  localStorage.setItem(queueKey(scope), JSON.stringify(queue))
}

export function enqueuePresenceAction(
  scope: PresenceQueueScope,
  action: Omit<PresenceAction, 'id' | 'createdAt'> & Partial<Pick<PresenceAction, 'id' | 'createdAt'>>,
) {
  const queue = readQueue(scope)
  const next: PresenceAction = {
    ...action,
    id: action.id ?? crypto.randomUUID(),
    createdAt: action.createdAt ?? new Date().toISOString(),
  } as PresenceAction
  if (!queue.some(item => item.id === next.id)) {
    queue.push(next)
    writeQueue(scope, queue)
  }
  return next
}

export function getPresenceQueue(scope?: PresenceQueueScope) {
  // Never fall back to the old global queue: its owner cannot be established
  // safely after a user or workspace switch.
  return scope ? readQueue(scope) : []
}

export function removePresenceAction(scope: PresenceQueueScope, id: string) {
  writeQueue(scope, readQueue(scope).filter(item => item.id !== id))
}

export function clearPresenceQueue(scope: PresenceQueueScope) {
  localStorage.removeItem(queueKey(scope))
}

/**
 * Old queue records have no trustworthy staff/workspace owner. Keep them in
 * place and surface a manual-review warning instead of replaying them under
 * whichever account happens to sign in next.
 */
export function hasLegacyPresenceQueue() {
  try {
    const raw = localStorage.getItem(LEGACY_KEY)
    if (!raw) return false
    const parsed = JSON.parse(raw)
    return !Array.isArray(parsed) || parsed.length > 0
  } catch {
    return true
  }
}

/**
 * Replay only actions belonging to the active staff/workspace. An action is
 * removed only after the server confirms success. Any error stops this ordered
 * batch and leaves the failed and later actions intact for retry or review.
 *
 * Callers must pass the same p_client_event_id on every retry so server-side
 * idempotency can safely handle a response lost after a successful commit.
 */
export async function flushPresenceQueue(
  scope: PresenceQueueScope,
  kinds: readonly PresenceActionKind[],
  execute: (action: PresenceAction) => Promise<void>,
) {
  const allowed = new Set<PresenceActionKind>(kinds)
  const pending = () => getPresenceQueue(scope).filter(item => allowed.has(item.kind))
  const batch = pending()
  let processed = 0

  for (const action of batch) {
    try {
      await execute(action)
      removePresenceAction(scope, action.id)
      processed += 1
    } catch (error) {
      return {
        processed,
        pending: pending().length,
        blockedActionId: action.id,
        error,
      }
    }
  }

  return {
    processed,
    pending: pending().length,
    blockedActionId: null,
    error: null,
  }
}

export function presenceNetworkState() {
  return typeof navigator !== 'undefined' && navigator.onLine ? 'online' : 'offline'
}
