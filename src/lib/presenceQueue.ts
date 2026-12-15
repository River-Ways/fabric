export type PresenceAction =
  | { id: string; kind: 'clock_in' | 'clock_out'; createdAt: string; payload: Record<string, unknown> }
  | { id: string; kind: 'start_visit' | 'complete_visit'; createdAt: string; payload: Record<string, unknown> }

const KEY = 'avenize:presence-queue:v1'
const RECOVERY_KEY = 'avenize:presence-queue:v1:recovery'

function isPresenceAction(value: unknown): value is PresenceAction {
  if (!value || typeof value !== 'object') return false
  const item = value as Record<string, unknown>
  return typeof item.id === 'string'
    && typeof item.createdAt === 'string'
    && ['clock_in', 'clock_out', 'start_visit', 'complete_visit'].includes(String(item.kind))
    && typeof item.payload === 'object'
    && item.payload !== null
    && !Array.isArray(item.payload)
}

function preserveUnreadableQueue(raw: string) {
  // Preserve the original bytes before allowing a fresh queue to be written.
  // If recovery storage is itself unreadable or full, fail closed and leave the source untouched.
  const existing = localStorage.getItem(RECOVERY_KEY)
  const recovery = existing ? JSON.parse(existing) : []
  if (!Array.isArray(recovery)) throw new Error('Presence queue recovery data is invalid; original queue was left untouched.')
  if (!recovery.some((entry: unknown) => !!entry && typeof entry === 'object' && (entry as { raw?: unknown }).raw === raw)) {
    recovery.push({ capturedAt: new Date().toISOString(), raw })
    localStorage.setItem(RECOVERY_KEY, JSON.stringify(recovery))
  }
  // Remove the active copy only after its recovery copy is durable.
  localStorage.removeItem(KEY)
}

function readQueue(): PresenceAction[] {
  const raw = localStorage.getItem(KEY)
  if (!raw) return []

  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch {
    preserveUnreadableQueue(raw)
    return []
  }

  if (Array.isArray(parsed) && parsed.every(isPresenceAction)) return parsed

  preserveUnreadableQueue(raw)
  return []
}

function writeQueue(queue: PresenceAction[]) {
  localStorage.setItem(KEY, JSON.stringify(queue))
}

export function enqueuePresenceAction(action: Omit<PresenceAction, 'id' | 'createdAt'> & Partial<Pick<PresenceAction, 'id' | 'createdAt'>>) {
  const queue = readQueue()
  const next: PresenceAction = {
    ...action,
    id: action.id ?? crypto.randomUUID(),
    createdAt: action.createdAt ?? new Date().toISOString(),
  } as PresenceAction
  if (!queue.some(item => item.id === next.id)) {
    queue.push(next)
    writeQueue(queue)
  }
  return next
}

export function getPresenceQueue() {
  return readQueue()
}

export function removePresenceAction(id: string) {
  writeQueue(readQueue().filter(item => item.id !== id))
}

export function clearPresenceQueue() {
  localStorage.removeItem(KEY)
}

export function presenceNetworkState() {
  return typeof navigator !== 'undefined' && navigator.onLine ? 'online' : 'offline'
}
