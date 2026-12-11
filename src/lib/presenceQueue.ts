export type PresenceAction =
  | { id: string; kind: 'clock_in' | 'clock_out'; createdAt: string; payload: Record<string, unknown> }
  | { id: string; kind: 'start_visit' | 'complete_visit'; createdAt: string; payload: Record<string, unknown> }

const KEY_PREFIX = 'avenize:presence-queue:v2:'
function queueKey(userId: string) {
  if (!userId) throw new Error('A signed-in user is required to access the offline action queue.')
  return KEY_PREFIX + encodeURIComponent(userId)
}
function readQueue(userId: string): PresenceAction[] {
  if (!userId) return []
  try {
    const raw = localStorage.getItem(queueKey(userId))
    if (!raw) return []
    const parsed: unknown = JSON.parse(raw)
    return Array.isArray(parsed) ? parsed.filter(item => item && typeof item.id === 'string' && typeof item.kind === 'string' && item.payload && typeof item.payload === 'object') as PresenceAction[] : []
  } catch { return [] }
}
function writeQueue(userId: string, queue: PresenceAction[]) { localStorage.setItem(queueKey(userId), JSON.stringify(queue)) }
export function enqueuePresenceAction(userId: string, action: Omit<PresenceAction, 'id' | 'createdAt'> & Partial<Pick<PresenceAction, 'id' | 'createdAt'>>) {
  const queue = readQueue(userId)
  const next: PresenceAction = { ...action, id: action.id ?? crypto.randomUUID(), createdAt: action.createdAt ?? new Date().toISOString() } as PresenceAction
  if (!queue.some(item => item.id === next.id)) { queue.push(next); writeQueue(userId, queue) }
  return next
}
export function getPresenceQueue(userId: string) { return readQueue(userId) }
export function removePresenceAction(userId: string, id: string) { if (userId) writeQueue(userId, readQueue(userId).filter(item => item.id !== id)) }
export function clearPresenceQueue(userId: string) { if (userId) localStorage.removeItem(queueKey(userId)) }
export function presenceNetworkState() { return typeof navigator !== 'undefined' && navigator.onLine ? 'online' : 'offline' }
