export type PresenceAction =
  | { id: string; kind: 'clock_in' | 'clock_out'; createdAt: string; payload: Record<string, unknown> }
  | { id: string; kind: 'start_visit' | 'complete_visit'; createdAt: string; payload: Record<string, unknown> }

export type PresenceQueueState = {
  actions: PresenceAction[]
  available: boolean
  error: string | null
}

const KEY = 'avenize:presence-queue:v1'

// Only one tab should replay queued events at a time. Web Locks is optional;
// browsers without it retain the existing server-side idempotency safeguards.
export function withPresenceQueueSyncLock<T>(task: () => Promise<T>): Promise<T> {
  if (typeof navigator === 'undefined') return task()
  const lockManager = (navigator as Navigator & {
    locks?: { request: <Result>(name: string, callback: () => Promise<Result>) => Promise<Result> }
  }).locks
  return lockManager ? lockManager.request('avenize:presence-queue:sync', task) : task()
}
const VALID_KINDS = new Set(['clock_in', 'clock_out', 'start_visit', 'complete_visit'])

function readQueueOrThrow(): PresenceAction[] {
  let raw: string | null
  try {
    raw = localStorage.getItem(KEY)
  } catch (error) {
    throw new Error('Offline event storage is unavailable in this browser.', { cause: error })
  }
  if (!raw) return []

  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch (error) {
    throw new Error('Saved offline events could not be read because the local queue is damaged. Existing data has been preserved.', { cause: error })
  }

  if (!Array.isArray(parsed) || parsed.some((item) =>
    !item
    || typeof item !== 'object'
    || typeof item.id !== 'string'
    || !item.id
    || !VALID_KINDS.has(item.kind)
    || typeof item.createdAt !== 'string'
    || !item.payload
    || typeof item.payload !== 'object'
    || Array.isArray(item.payload)
  )) {
    throw new Error('Saved offline events have an invalid format. Existing data has been preserved.')
  }

  return parsed as PresenceAction[]
}

function writeQueue(queue: PresenceAction[]) {
  localStorage.setItem(KEY, JSON.stringify(queue))
}

export function getPresenceQueueState(): PresenceQueueState {
  try {
    return { actions: readQueueOrThrow(), available: true, error: null }
  } catch (error) {
    return {
      actions: [],
      available: false,
      error: error instanceof Error ? error.message : 'Offline event storage is unavailable.',
    }
  }
}

export function getPresenceQueue() {
  return getPresenceQueueState().actions
}

export function enqueuePresenceAction(action: Omit<PresenceAction, 'id' | 'createdAt'> & Partial<Pick<PresenceAction, 'id' | 'createdAt'>>) {
  const state = getPresenceQueueState()
  if (!state.available) return null

  const next: PresenceAction = {
    ...action,
    id: action.id ?? crypto.randomUUID(),
    createdAt: action.createdAt ?? new Date().toISOString(),
  } as PresenceAction
  if (!state.actions.some(item => item.id === next.id)) {
    try {
      writeQueue([...state.actions, next])
    } catch {
      return null
    }
  }
  return next
}

export function removePresenceAction(id: string) {
  const state = getPresenceQueueState()
  if (!state.available) return false
  try {
    writeQueue(state.actions.filter(item => item.id !== id))
    return true
  } catch {
    return false
  }
}

export function clearPresenceQueue() {
  localStorage.removeItem(KEY)
}

export function presenceNetworkState() {
  return typeof navigator !== 'undefined' && navigator.onLine ? 'online' : 'offline'
}
