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
