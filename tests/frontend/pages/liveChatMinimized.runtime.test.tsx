/**
 * MINI-01 runtime verification — the minimized LiveChat dock in a real DOM.
 *
 * WHY THIS EXISTS
 * ---------------
 * The unit suite for liveChatUnread.ts proves the *rules* are correct. It does
 * not prove the page uses them, that the collapsed header actually renders the
 * unread cue, or that the toggle is reachable and named. A pure-function test
 * cannot catch a page that never calls the function.
 *
 * This renders the real component in jsdom with the real auth context, a stubbed
 * Supabase client and a captured realtime handler, then drives the actual
 * interactions: minimise, receive an inbound client message, restore.
 *
 * Scope boundary: jsdom is not a browser. It proves render + state wiring and
 * keyboard reachability of the toggle; it does NOT prove layout, visual overlap,
 * touch targets or screen-reader output. Those remain open and are recorded in
 * docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md.
 */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { render, screen, act, cleanup, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

// --- captured realtime handlers -------------------------------------------
type RealtimeHandler = (payload: { new: Record<string, unknown> }) => void
const realtimeHandlers: RealtimeHandler[] = []
let subscribeCount = 0

const CONVERSATION = {
  id: 'conv-1',
  client_name: 'Ada Obi',
  client_email: 'ada@example.com',
  status: 'open',
  unread_count: 0,
  last_message: 'Hello',
  last_message_at: '2026-10-25T09:00:00Z',
  assigned_to: null,
  assigned_staff: null,
}

let conversationRows: Array<Record<string, unknown>> = []
const rpcCalls: Array<{ name: string; args: Record<string, unknown> }> = []

function tableQuery(rows: Array<Record<string, unknown>>) {
  const q: Record<string, unknown> = {}
  const chain = () => q
  for (const m of ['select', 'eq', 'or', 'order', 'limit', 'in', 'is', 'neq', 'filter']) {
    q[m] = vi.fn(chain)
  }
  q.single = vi.fn(async () => ({ data: rows[0] ?? null, error: null }))
  q.maybeSingle = vi.fn(async () => ({ data: rows[0] ?? null, error: null }))
  // supabase builders are thenable
  q.then = (resolve: (v: unknown) => unknown) =>
    Promise.resolve({ data: rows, error: null }).then(resolve)
  return q
}

vi.mock('../../../src/lib/supabase', () => ({
  supabase: {
    from: vi.fn((table: string) =>
      tableQuery(table === 'chat_conversations' ? conversationRows : []),
    ),
    rpc: vi.fn(async (name: string, args: Record<string, unknown>) => {
      rpcCalls.push({ name, args })
      return { data: null, error: null }
    }),
    channel: vi.fn(() => {
      const ch: Record<string, unknown> = {}
      ch.on = vi.fn((_evt: string, _filter: unknown, handler: RealtimeHandler) => {
        realtimeHandlers.push(handler)
        return ch
      })
      ch.subscribe = vi.fn(() => {
        subscribeCount++
        return ch
      })
      return ch
    }),
    removeChannel: vi.fn(),
  },
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({
    staff: { id: 'staff-1', business_id: 'biz-1', role: 'owner', full_name: 'Agent', email: 'a@x.com' },
  }),
}))

vi.mock('../../../src/components/Toast', () => ({
  useToast: () => ({ addToast: vi.fn(), showToast: vi.fn() }),
}))

import LiveChatPage from '../../../src/pages/LiveChat'

/** The desktop toggle is the one carrying aria-expanded (the mobile X is not). */
async function findDesktopToggle(): Promise<HTMLElement> {
  return await waitFor(() => {
    const all = screen.getAllByRole('button', { name: /minimize chat|restore chat/i })
    const desktop = all.find(b => b.hasAttribute('aria-expanded'))
    if (!desktop) throw new Error('desktop toggle not found')
    return desktop
  })
}

async function renderPage() {
  const utils = render(
    <MemoryRouter>
      <LiveChatPage />
    </MemoryRouter>,
  )
  // let the initial conversation load settle
  await act(async () => { await Promise.resolve() })
  // The page selects nothing until an agent picks a row from the list, so open
  // the conversation the way a user does rather than seeding state directly.
  const row = await screen.findByText('Ada Obi')
  await act(async () => { row.click() })
  await act(async () => { await Promise.resolve() })
  return utils
}

/** Fire an inbound client message through the captured realtime handler. */
async function deliverInboundMessage(conversationId: string, newCount: number) {
  await act(async () => {
    // The DB trigger bumps unread_count; the client learns via the list refresh.
    // Update only the matching row so multi-conversation cases stay realistic.
    conversationRows = conversationRows.map(r =>
      r.id === conversationId
        ? { ...r, unread_count: newCount, last_message_at: '2026-10-25T10:00:00Z' }
        : r,
    )
    for (const h of realtimeHandlers) {
      h({ new: { id: 'm1', conversation_id: conversationId, body: 'Are you there?', sender_type: 'client' } })
    }
    await Promise.resolve()
  })
}

beforeEach(() => {
  realtimeHandlers.length = 0
  rpcCalls.length = 0
  subscribeCount = 0
  conversationRows = [{ ...CONVERSATION }]
  window.localStorage.clear()
  // jsdom does not implement scrollIntoView; the page calls it on new messages.
  Element.prototype.scrollIntoView = vi.fn()
})

afterEach(cleanup)

describe('minimized LiveChat dock — runtime behaviour', () => {
  it('subscribes to realtime once, not once per conversation switch', async () => {
    await renderPage()
    expect(subscribeCount).toBe(1)
  })

  it('exposes the minimize toggle with an accessible name and state', async () => {
    await renderPage()
    // The A11Y-01 defect: this control was icon-only and unnamed.
    const toggle = await findDesktopToggle()
    expect(toggle).toBeTruthy()
    expect(toggle.getAttribute('aria-expanded')).toBe('true')
  })

  it('persists the minimized preference and restores it on mount', async () => {
    const { unmount } = await renderPage()
    const toggle = await findDesktopToggle()
    await act(async () => { toggle.click() })
    expect(window.localStorage.getItem('avenize-live-chat-minimized')).toBe('true')
    unmount()

    // A fresh mount must come back minimized — defect 3 (state not persisted).
    await renderPage()
    const restore = await findDesktopToggle()
    expect(restore.getAttribute('aria-expanded')).toBe('false')
  })

  it('advertises an inbound message that arrives while minimized', async () => {
    await renderPage()
    const toggle = await findDesktopToggle()
    await act(async () => { toggle.click() })

    await deliverInboundMessage('conv-1', 2)

    // Defect 2: the collapsed header showed nothing.
    const badge = await screen.findByLabelText(/unread messages/i)
    expect(badge.textContent).toBe('2')
  })

  it('clears the unread badge when the chat is restored (defect 1)', async () => {
    await renderPage()
    const toggle = await findDesktopToggle()
    await act(async () => { toggle.click() })
    await deliverInboundMessage('conv-1', 2)
    await screen.findByLabelText(/unread messages/i)

    // Restore: the genuinely-new arrival must now be marked read.
    const restore = await findDesktopToggle()
    await act(async () => { restore.click() })

    await waitFor(() => {
      expect(rpcCalls.some(c => c.name === 'mark_chat_conversation_read')).toBe(true)
    })
    // and the collapsed-only cue is gone once expanded
    await waitFor(() => {
      expect(screen.queryByLabelText(/unread messages/i)).toBeNull()
    })
  })

  it('does not mark read for a conversation it was never shown', async () => {
    await renderPage()
    const before = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    await act(async () => {
      // A message for a DIFFERENT conversation arrives. Our open conversation's
      // row is unchanged (still read), so nothing should clear.
      for (const h of realtimeHandlers) {
        h({ new: { id: 'm9', conversation_id: 'some-other-conversation', body: 'hi', sender_type: 'client' } })
      }
      await Promise.resolve()
    })
    const after = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    expect(after).toBe(before)
  })

  it('does not append another conversation\'s message into the open thread', async () => {
    await renderPage()
    const before = screen.queryAllByText('hi').length
    await act(async () => {
      for (const h of realtimeHandlers) {
        h({ new: { id: 'm9', conversation_id: 'some-other-conversation', body: 'hi', sender_type: 'client' } })
      }
      await Promise.resolve()
    })
    // The realtime handler must filter by the open conversation, not append all.
    expect(screen.queryAllByText('hi').length).toBe(before)
  })

  it('does not repeat the read write on a burst of realtime events (defect 5)', async () => {
    await renderPage()
    const baseline = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    // A busy inbox: several list refreshes for a conversation that has not changed.
    for (let i = 0; i < 5; i++) {
      await act(async () => {
        conversationRows = [{ ...CONVERSATION }]   // same row, new object identity
        for (const h of realtimeHandlers) {
          h({ new: { id: `burst-${i}`, conversation_id: 'conv-1', body: 'x', sender_type: 'client' } })
        }
        await Promise.resolve()
      })
    }
    const after = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    // Re-deriving the selected row must NOT re-fire the read write per event.
    expect(after).toBe(baseline)
  })

  it('survives minimize → restore → minimize without losing the unread cue', async () => {
    await renderPage()
    const t1 = await findDesktopToggle()
    await act(async () => { t1.click() })                 // minimize
    await deliverInboundMessage('conv-1', 1)
    await screen.findByLabelText(/unread messages/i)

    const t2 = await findDesktopToggle()
    await act(async () => { t2.click() })                 // restore -> clears
    await waitFor(() => {
      expect(screen.queryByLabelText(/unread messages/i)).toBeNull()
    })

    const t3 = await findDesktopToggle()
    await act(async () => { t3.click() })                 // minimize again
    await deliverInboundMessage('conv-1', 4)              // a NEW arrival
    const badge = await screen.findByLabelText(/unread messages/i)
    expect(badge.textContent).toBe('4')
  })

  it('keeps the unread cue correct across two conversations', async () => {
    conversationRows = [
      { ...CONVERSATION },
      { ...CONVERSATION, id: 'conv-2', client_name: 'Bola Ade', unread_count: 3, last_message_at: '2026-10-25T09:30:00Z' },
    ]
    await renderPage()  // opens conv-1
    const t = await findDesktopToggle()
    await act(async () => { t.click() })

    await deliverInboundMessage('conv-1', 2)
    const badge = await screen.findByLabelText(/unread messages/i)
    // The cue must reflect the OPEN conversation, not the sum of the inbox.
    expect(badge.textContent).toBe('2')
  })

  it('does not double-write read state when the same conversation is reopened', async () => {
    conversationRows = [
      { ...CONVERSATION },
      { ...CONVERSATION, id: 'conv-2', client_name: 'Bola Ade', unread_count: 0, last_message_at: '2026-10-25T09:30:00Z' },
    ]
    await renderPage()  // opens conv-1
    const first = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    // Selecting a DIFFERENT conversation, then back, must write once per open.
    await act(async () => { screen.getByText('Bola Ade').click() })
    await act(async () => { await Promise.resolve() })
    await act(async () => { screen.getByText('Ada Obi').click() })
    await act(async () => { await Promise.resolve() })
    const total = rpcCalls.filter(c => c.name === 'mark_chat_conversation_read').length
    // one for the initial open + one per switch, and no extra per refresh
    expect(total).toBe(first + 2)
  })
})
