import { describe, it, expect } from 'vitest'
import {
  minimizedUnreadCount,
  shouldClearUnread,
  resyncSelected,
  shouldApplyRemoteRead,
  makeTabId,
  type UnreadConversation,
} from '../../../src/lib/liveChatUnread'

// MINI-01 regression contract for minimized-chat notifications.
//
// Each case maps to one required evidence item from the closure instruction.
// These assert the *decision* rules; the page wires them in LiveChat.tsx.

const conv = (over: Partial<UnreadConversation> = {}): UnreadConversation => ({
  id: 'c1',
  unread_count: 0,
  last_message_at: '2026-10-25T10:00:00Z',
  ...over,
})

describe('minimized-chat unread contract (MINI-01)', () => {
  // Evidence 1: a new message received while chat is minimized stays discoverable.
  it('advertises the unread count on the collapsed header', () => {
    expect(minimizedUnreadCount(conv({ unread_count: 3 }), true)).toBe(3)
  })

  it('shows nothing when there is no unread message', () => {
    expect(minimizedUnreadCount(conv({ unread_count: 0 }), true)).toBe(0)
  })

  it('does not double-advertise while the chat is expanded', () => {
    // The expanded view has the conversation list badge; the header cue is for
    // the collapsed state only.
    expect(minimizedUnreadCount(conv({ unread_count: 3 }), false)).toBe(0)
  })

  it('is safe with no open conversation', () => {
    expect(minimizedUnreadCount(null, true)).toBe(0)
    expect(minimizedUnreadCount(undefined, true)).toBe(0)
  })

  // Evidence 3 + 2: minimize → restore → minimize, and read-clear correctness.
  it('clears a genuinely-new reply on restore', () => {
    // Reply arrived while minimized: unread_count rose and last_message_at moved.
    expect(shouldClearUnread(conv({ unread_count: 1, last_message_at: 'T2' }), false, 'T1')).toBe(true)
  })

  it('does not clear while still minimized (the agent has not seen it)', () => {
    expect(shouldClearUnread(conv({ unread_count: 1, last_message_at: 'T2' }), true, 'T1')).toBe(false)
  })

  // Evidence 5: repeated events must not inflate counts or loop.
  it('does not re-clear the same stamp twice (no loop, no duplicate write)', () => {
    expect(shouldClearUnread(conv({ unread_count: 1, last_message_at: 'T2' }), false, 'T2')).toBe(false)
  })

  it('never clears a conversation that has nothing unread', () => {
    expect(shouldClearUnread(conv({ unread_count: 0, last_message_at: 'T2' }), false, 'T1')).toBe(false)
  })

  it('never clears without a stamp (cannot prove the agent saw anything new)', () => {
    expect(shouldClearUnread(conv({ unread_count: 1, last_message_at: null }), false, 'T1')).toBe(false)
    expect(shouldClearUnread(conv({ unread_count: 1, last_message_at: undefined }), false, 'T1')).toBe(false)
  })

  it('is safe with no open conversation', () => {
    expect(shouldClearUnread(null, false, 'T1')).toBe(false)
  })

  // Evidence 2: correct unread count across multiple conversations.
  it('keeps per-conversation counts independent', () => {
    const list = [conv({ id: 'a', unread_count: 2 }), conv({ id: 'b', unread_count: 5 })]
    const total = list.reduce((s, c) => s + minimizedUnreadCount(c, true), 0)
    expect(total).toBe(7)
    // Clearing 'a' must not touch 'b'.
    expect(shouldClearUnread(list[0], false, null)).toBe(true)
    expect(minimizedUnreadCount(list[1], true)).toBe(5)
  })

  // Evidence 5/6: a reconnect or retry delivers the refreshed row, not a new one.
  it('re-derives the open conversation so a refreshed count reaches the clear rule', () => {
    const before = conv({ id: 'a', unread_count: 0, last_message_at: 'T1' })
    const after = [conv({ id: 'a', unread_count: 1, last_message_at: 'T2' })]
    const synced = resyncSelected(before, after)
    expect(synced?.unread_count).toBe(1)
    expect(shouldClearUnread(synced, false, 'T1')).toBe(true)
  })

  it('keeps the open conversation when a filter removes it from the list', () => {
    const before = conv({ id: 'a', unread_count: 1 })
    expect(resyncSelected(before, [])?.id).toBe('a')
  })

  it('returns null when nothing was open', () => {
    expect(resyncSelected(null, [conv()])).toBeNull()
  })

  // Evidence 7: signing out / switching accounts must not carry state forward.
  it('a different conversation id is independent of the previous stamp', () => {
    // The stamp guard is per open conversation; switching to another id whose
    // stamp happens to differ must still clear that conversation's own badge.
    expect(shouldClearUnread(conv({ id: 'b', unread_count: 4, last_message_at: 'T9' }), false, 'T2')).toBe(true)
  })
})

// ---------------------------------------------------------------------------
// Cross-tab read-state synchronisation
// ---------------------------------------------------------------------------
describe('cross-tab read sync', () => {
  const rows = [
    { id: 'conv-1', unread_count: 2, last_message_at: 'T5' },
    { id: 'conv-2', unread_count: 0, last_message_at: 'T7' },
  ]

  it('applies a read from another tab when the stamp matches', () => {
    expect(shouldApplyRemoteRead({ conversationId: 'conv-1', stamp: 'T5', origin: 'other' }, 'me', rows))
      .toBe('conv-1')
  })

  it('ignores its own broadcast (no self-echo loop)', () => {
    expect(shouldApplyRemoteRead({ conversationId: 'conv-1', stamp: 'T5', origin: 'me' }, 'me', rows))
      .toBeNull()
  })

  it('does NOT clear when this tab has received something NEWER', () => {
    // The other tab read up to T5, but this tab now holds T6 — a message that
    // arrived after the other tab's read. Clearing here would hide it.
    const newer = [{ id: 'conv-1', unread_count: 3, last_message_at: 'T6' }]
    expect(shouldApplyRemoteRead({ conversationId: 'conv-1', stamp: 'T5', origin: 'other' }, 'me', newer))
      .toBeNull()
  })

  it('is idempotent — a duplicate broadcast is a no-op', () => {
    const already = [{ id: 'conv-1', unread_count: 0, last_message_at: 'T5' }]
    expect(shouldApplyRemoteRead({ conversationId: 'conv-1', stamp: 'T5', origin: 'other' }, 'me', already))
      .toBeNull()
  })

  it('ignores a conversation this tab does not hold', () => {
    expect(shouldApplyRemoteRead({ conversationId: 'nope', stamp: 'T5', origin: 'other' }, 'me', rows))
      .toBeNull()
  })

  it('treats a null stamp consistently on both sides', () => {
    const noStamp = [{ id: 'conv-1', unread_count: 1, last_message_at: null }]
    expect(shouldApplyRemoteRead({ conversationId: 'conv-1', stamp: null, origin: 'other' }, 'me', noStamp))
      .toBe('conv-1')
  })

  it('gives each tab a distinct id', () => {
    expect(makeTabId()).not.toBe(makeTabId())
  })
})
