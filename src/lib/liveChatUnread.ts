// Minimized-chat unread rules (MINI-01).
//
// The Live Chat dock lets an agent collapse a conversation to its header. Two
// things must stay true while it is collapsed: the reply is still discoverable,
// and the badge reflects the real unread state. Both are decided here as pure
// functions so the contract can be asserted without rendering the page.
//
// The server owns the count: `chat_msg_touch_conv` (046_missing_table_backfill)
// increments `chat_conversations.unread_count` when a client message lands.
// These helpers decide only what the UI shows and when it may clear.

/** The fields the unread rules need from a conversation row. */
export interface UnreadConversation {
  id: string
  unread_count: number
  last_message_at?: string | null
}

/**
 * How many unread messages the collapsed header should show.
 * A minimized conversation that received a reply must advertise it, otherwise
 * collapsing the chat silently hides the customer's message.
 */
export function minimizedUnreadCount(
  conversation: Pick<UnreadConversation, 'unread_count'> | null | undefined,
  isMinimized: boolean,
): number {
  if (!isMinimized || !conversation) return 0
  return conversation.unread_count > 0 ? conversation.unread_count : 0
}

/**
 * Whether opening a conversation may clear its unread badge.
 *
 * Cleared only when the conversation is open (not minimized) AND its
 * `last_message_at` differs from the stamp already cleared. Keying on the
 * timestamp — not on the conversation id alone — is what makes this correct:
 * a reply that arrives while the SAME conversation is open advances
 * `last_message_at`, so it is treated as new and cleared, whereas re-running
 * the effect with an unchanged stamp does not clear again (no loop, and no
 * clearing of a badge the agent has not actually seen).
 */
export function shouldClearUnread(
  conversation: UnreadConversation | null | undefined,
  isMinimized: boolean,
  alreadyClearedStamp: string | null,
): boolean {
  if (!conversation || isMinimized) return false
  if (conversation.unread_count <= 0) return false
  const stamp = conversation.last_message_at ?? null
  if (!stamp) return false
  return stamp !== alreadyClearedStamp
}

/**
 * Re-derive the open conversation from a freshly loaded list.
 *
 * The page holds the selected row as an object. A refresh returns new objects,
 * so without re-deriving, the open conversation keeps its pre-refresh
 * `unread_count` and a reply that arrived while minimized never reaches the
 * clear rule. Falls back to the previous object when the row is no longer in
 * the (filtered) list, so an open chat is never silently dropped.
 */
export function resyncSelected<T extends { id: string }>(
  previous: T | null,
  refreshed: T[],
): T | null {
  if (!previous) return null
  return refreshed.find(c => c.id === previous.id) ?? previous
}

// ---------------------------------------------------------------------------
// Cross-tab read-state synchronisation
// ---------------------------------------------------------------------------
//
// The dock keeps read state in React state, which is per-tab. Without a
// cross-tab signal, reading a conversation in one tab leaves a stale unread
// badge in another — the agent sees a notification for a message they have
// already read. BroadcastChannel is the browser primitive for this; the page
// falls back to a `storage` event so older engines still sync.

export const READ_SYNC_CHANNEL = 'avenize-chat-read'

export interface ReadSyncMessage {
  conversationId: string
  /** The `last_message_at` the clearing tab had seen. */
  stamp: string | null
  /** Originating tab id, so a tab can ignore its own echo. */
  origin: string
}

/**
 * Whether a read acknowledgement from ANOTHER tab should change this tab.
 *
 * Deliberately conservative: it applies only when this tab still holds the
 * exact badge the other tab cleared. That makes a duplicate or out-of-order
 * broadcast a no-op instead of clearing a badge for a message this tab has not
 * seen — a message that arrived after the other tab's read must stay unread.
 */
export function shouldApplyRemoteRead(
  msg: ReadSyncMessage,
  tabId: string,
  conversations: Array<Pick<UnreadConversation, 'id' | 'unread_count' | 'last_message_at'>>,
): string | null {
  if (!msg || msg.origin === tabId) return null
  const row = conversations.find(c => c.id === msg.conversationId)
  if (!row) return null
  if (row.unread_count <= 0) return null
  if ((row.last_message_at ?? null) !== (msg.stamp ?? null)) return null
  return row.id
}

/** A per-tab identity so a tab can recognise and drop its own broadcasts. */
export function makeTabId(): string {
  return `tab-${Math.random().toString(36).slice(2)}-${Date.now().toString(36)}`
}

export interface ReadSyncTransport {
  publish: (msg: ReadSyncMessage) => void
  subscribe: (fn: (msg: ReadSyncMessage) => void) => () => void
  close: () => void
}

/**
 * Cross-tab transport: BroadcastChannel where available, else `storage` events.
 * Never throws — a browser without either primitive degrades to no sync rather
 * than breaking the dock.
 */
export function createReadSyncTransport(): ReadSyncTransport {
  const noop: ReadSyncTransport = { publish: () => {}, subscribe: () => () => {}, close: () => {} }
  try {
    if (typeof BroadcastChannel !== 'undefined') {
      const bc = new BroadcastChannel(READ_SYNC_CHANNEL)
      return {
        publish: msg => { try { bc.postMessage(msg) } catch { /* ignore */ } },
        subscribe: fn => {
          const handler = (e: MessageEvent) => fn(e.data as ReadSyncMessage)
          bc.addEventListener('message', handler as EventListener)
          return () => bc.removeEventListener('message', handler as EventListener)
        },
        close: () => { try { bc.close() } catch { /* ignore */ } },
      }
    }
    if (typeof window !== 'undefined' && window.addEventListener) {
      const KEY = `${READ_SYNC_CHANNEL}:msg`
      return {
        publish: msg => { try { window.localStorage.setItem(KEY, JSON.stringify(msg)) } catch { /* ignore */ } },
        subscribe: fn => {
          const handler = (e: StorageEvent) => {
            if (e.key !== KEY || !e.newValue) return
            try { fn(JSON.parse(e.newValue) as ReadSyncMessage) } catch { /* ignore */ }
          }
          window.addEventListener('storage', handler)
          return () => window.removeEventListener('storage', handler)
        },
        close: () => {},
      }
    }
  } catch {
    return noop
  }
  return noop
}
