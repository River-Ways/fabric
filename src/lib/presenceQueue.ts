export type PresenceAction =
  | { id: string; kind: 'clock_in' | 'clock_out'; createdAt: string; payload: Record<string, unknown> }
  | { id: string; kind: 'start_visit' | 'complete_visit'; createdAt: string; payload: Record<string, unknown> }

const KEY_PREFIX = 'avenize:presence-queue:v2:'
const PRESENCE_ACTION_KINDS = new Set<PresenceAction['kind']>([
  'clock_in',
  'clock_out',
  'start_visit',
  'complete_visit',
])

const CLIENT_EVENT_ID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function queueKey(userId: string) {
  if (!userId) throw new Error('A signed-in user is required to access the offline action queue.')
  return KEY_PREFIX + encodeURIComponent(userId)
}

function isPresenceAction(value: unknown): value is PresenceAction {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false
  const action = value as Record<string, unknown>
  if (typeof action.id !== 'string' || action.id.trim().length === 0) return false
  if (typeof action.kind !== 'string' || !PRESENCE_ACTION_KINDS.has(action.kind as PresenceAction['kind'])) return false
  if (typeof action.createdAt !== 'string' || !Number.isFinite(Date.parse(action.createdAt))) return false
  if (!action.payload || typeof action.payload !== 'object' || Array.isArray(action.payload)) return false
  const clientEventId = (action.payload as Record<string, unknown>).p_client_event_id
  // The server RPCs accept UUID idempotency keys. Reject malformed persisted
  // entries before replay so an offline action cannot become a permanent retry.
  if (typeof clientEventId !== 'string' || !CLIENT_EVENT_ID_RE.test(clientEventId)) return false
  return true
}

function readQueue(userId: string): PresenceAction[] {
  if (!userId) return []
  try {
    const raw = localStorage.getItem(queueKey(userId))
    if (!raw) return []
    const parsed: unknown = JSON.parse(raw)
    return Array.isArray(parsed) ? parsed.filter(isPresenceAction) : []
  } catch { return [] }
}

function writeQueue(userId: string, queue: PresenceAction[]) {
  localStorage.setItem(queueKey(userId), JSON.stringify(queue))
}

export function enqueuePresenceAction(userId: string, action: Omit<PresenceAction, 'id' | 'createdAt'> & Partial<Pick<PresenceAction, 'id' | 'createdAt'>>) {
  const queue = readQueue(userId)
  const next: PresenceAction = { ...action, id: action.id ?? crypto.randomUUID(), createdAt: action.createdAt ?? new Date().toISOString() } as PresenceAction
  if (!queue.some(item => item.id === next.id)) {
    queue.push(next)
    try { writeQueue(userId, queue) } catch { throw new Error('OFFLINE_QUEUE_UNAVAILABLE') }
  }
  return next
}

export function getPresenceQueue(userId: string) { return readQueue(userId) }
export function removePresenceAction(userId: string, id: string) { if (userId) writeQueue(userId, readQueue(userId).filter(item => item.id !== id)) }
export function clearPresenceQueue(userId: string) { if (userId) localStorage.removeItem(queueKey(userId)) }
export function presenceNetworkState() { return typeof navigator !== 'undefined' && navigator.onLine ? 'online' : 'offline' }
