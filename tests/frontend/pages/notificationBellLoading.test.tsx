import { describe, expect, it, vi, beforeEach } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  staff: { id: 'staff-1', user_id: 'user-1', business_id: 'business-1' } as { id: string; user_id: string; business_id: string } | null,
  response: { data: [] as unknown[], error: null as Error | null },
  query: vi.fn(),
  channel: vi.fn(),
  write: vi.fn(),
  pendingWrite: null as Promise<{ error: Error | null }> | null,
  pending: null as Promise<{ data: unknown[]; error: Error | null }> | null,
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: mocks.staff }),
}))

vi.mock('../../../src/lib/supabase', () => {
  // Faithful supabase-js builder. Two properties matter and both were got wrong
  // by earlier mocks in this file:
  //  1. `.from()` returns a NEW builder. A single shared object with a mutable
  //     mode flag is not faithful: an interleaved `.from()` from a concurrent
  //     load resets the mode, so a write silently awaits the read response and
  //     the component's error path never runs.
  //  2. Every method returns the same thenable builder; only awaiting settles.
  //     An `async () => value` terminal returns a REAL Promise, which cannot be
  //     chained (`.eq().or()`) and orphans a rejection into an unhandled error.
  const makeBuilder = (mode: () => 'read' | 'write') => {
    const b: Record<string, unknown> = {}
    b.select = () => b
    b.or = (filter: string) => { mocks.query(filter); return b }
    b.order = () => b
    b.limit = () => b
    b.update = () => b
    b.delete = () => b
    b.eq = () => b
    b.in = () => b
    const settle = () =>
      mode() === 'write' ? (mocks.pendingWrite ?? mocks.write()) : (mocks.pending ?? mocks.response)
    b.then = (resolve: (v: unknown) => unknown, reject?: (e: unknown) => unknown) =>
      Promise.resolve(settle()).then(resolve, reject)
    b.catch = (reject: (e: unknown) => unknown) => (b.then as (r: unknown, j: unknown) => unknown)(undefined, reject)
    return b
  }
  return {
    supabase: {
      from: () => {
        let m: 'read' | 'write' = 'read'
        const b = makeBuilder(() => m)
        const update = b.update as () => unknown
        const del = b.delete as () => unknown
        b.update = () => { m = 'write'; return update() }
        b.delete = () => { m = 'write'; return del() }
        return b
      },
      channel: (...args: unknown[]) => {
        mocks.channel(...args)
        // supabase-js RealtimeChannel.on() is CHAINABLE: the bell registers one
        // subscription per recipient addressing style (staff_id, then user_id).
        // A mock whose on() returns a bare { subscribe } makes the second .on()
        // a TypeError, which is a mock defect, not a product one.
        const channel = {
          on: () => channel,
          subscribe: () => channel,
        }
        return channel
      },
      removeChannel: () => undefined,
    },
  }
})

import NotificationBell from '../../../src/components/NotificationBell'

describe('NotificationBell loading states', () => {
  beforeEach(() => {
    mocks.staff = { id: 'staff-1', user_id: 'user-1', business_id: 'business-1' }
    mocks.response = { data: [], error: null }
    mocks.query.mockClear()
    mocks.channel.mockClear()
    mocks.pendingWrite = null
    mocks.write.mockReset()
    mocks.write.mockResolvedValue({ error: null })
    mocks.pending = null
  })

  it('shows an empty inbox only after a successful fetch', async () => {
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    expect(await screen.findByText('No notifications yet')).toBeTruthy()
    expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-1,user_id.eq.user-1')
  })

  it('shows a retry action after a failed fetch and recovers', async () => {
    mocks.response = { data: [], error: new Error('temporarily unavailable') }
    const consoleSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      render(<MemoryRouter><NotificationBell /></MemoryRouter>)
      fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
      expect(await screen.findByRole('alert')).toBeTruthy()
      expect(screen.queryByText('No notifications yet')).toBeNull()
      mocks.response = { data: [], error: null }
      fireEvent.click(screen.getByRole('button', { name: 'Try again' }))
      await waitFor(() => expect(screen.getByText('No notifications yet')).toBeTruthy())
      expect(mocks.query).toHaveBeenCalledTimes(2)
    } finally {
      consoleSpy.mockRestore()
    }
  })
  it('does not show the previous recipient inbox after switching accounts', async () => {
    mocks.response = {
      data: [{
        id: 'n-1', type: 'system', title: 'Private notice for staff one',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    const view = render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    expect(await screen.findByText('Private notice for staff one')).toBeTruthy()

    mocks.staff = { id: 'staff-2', user_id: 'user-2', business_id: 'business-2' }
    mocks.response = { data: [], error: new Error('temporarily unavailable') }
    const consoleSpy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      view.rerender(<MemoryRouter><NotificationBell /></MemoryRouter>)
      expect(await screen.findByRole('alert')).toBeTruthy()
      expect(screen.queryByText('Private notice for staff one')).toBeNull()
      expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-2,user_id.eq.user-2')
    } finally {
      consoleSpy.mockRestore()
    }
  })

  it('clears the previous recipient inbox on sign-out', async () => {
    mocks.response = {
      data: [{
        id: 'n-signout', type: 'system', title: 'Confidential notification',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    const view = render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    expect(await screen.findByText('Confidential notification')).toBeTruthy()
    mocks.staff = null
    view.rerender(<MemoryRouter><NotificationBell /></MemoryRouter>)
    await waitFor(() => expect(screen.queryByText('Confidential notification')).toBeNull())
  })

  it('handles a successful null notification payload without crashing', async () => {
    mocks.response = { data: null as unknown as unknown[], error: null }
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    expect(await screen.findByText('No notifications yet')).toBeTruthy()
    expect(screen.queryByRole('alert')).toBeNull()
  })

  it('ignores a late response from the previous staff account', async () => {
    let resolveFirst!: (value: { data: unknown[]; error: Error | null }) => void
    mocks.pending = new Promise((resolve) => { resolveFirst = resolve })
    const view = render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    await waitFor(() => expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-1,user_id.eq.user-1'))

    mocks.staff = { id: 'staff-2', user_id: 'user-2', business_id: 'business-2' }
    mocks.pending = null
    mocks.response = { data: [], error: null }
    view.rerender(<MemoryRouter><NotificationBell /></MemoryRouter>)
    await waitFor(() => expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-2,user_id.eq.user-2'))

    resolveFirst({
      data: [{
        id: 'old-account', type: 'system', title: 'Previous account secret',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    })
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    await waitFor(() => expect(screen.getByText('No notifications yet')).toBeTruthy())
    expect(screen.queryByText('Previous account secret')).toBeNull()
  })

  it('does not subscribe to realtime notifications without a staff identity', async () => {
    mocks.staff = null
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    expect(mocks.channel).not.toHaveBeenCalled()
    expect(mocks.query).not.toHaveBeenCalled()
  })

  it('rolls back a read update when the network throws', async () => {
    mocks.response = {
      data: [{
        id: 'read-rollback', type: 'system', title: 'Read rollback',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    mocks.write.mockRejectedValue(new Error('network offline'))
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      render(<MemoryRouter><NotificationBell /></MemoryRouter>)
      fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
      const item = await screen.findByText('Read rollback')
      await waitFor(() => expect(screen.getByRole('button', { name: /1 unread/ })).toBeTruthy())
      fireEvent.click(item)
      await waitFor(() => expect(mocks.write).toHaveBeenCalledTimes(1))
      await waitFor(() => expect(spy).toHaveBeenCalledWith(
        'Failed to mark notification as read:',
        expect.any(Error),
      ))
      expect(screen.getByRole('button', { name: /1 unread/ })).toBeTruthy()
    } finally {
      spy.mockRestore()
    }
  })

  it('does not restore previous-account notifications after a late failed write', async () => {
    mocks.response = {
      data: [{
        id: 'old-id', type: 'system', title: 'Previous account notification',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    let rejectWrite!: (error: Error) => void
    mocks.pendingWrite = new Promise((_resolve, reject) => { rejectWrite = reject })
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      const view = render(<MemoryRouter><NotificationBell /></MemoryRouter>)
      fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
      const oldNotice = await screen.findByText('Previous account notification')
      fireEvent.click(oldNotice)
      mocks.staff = { id: 'staff-2', user_id: 'user-2', business_id: 'business-2' }
      mocks.response = { data: [], error: null }
      view.rerender(<MemoryRouter><NotificationBell /></MemoryRouter>)
      await waitFor(() => expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-2,user_id.eq.user-2'))
      rejectWrite(new Error('connection lost'))
      await waitFor(() => expect(spy).toHaveBeenCalled())
      expect(screen.queryByText('Previous account notification')).toBeNull()
      expect(await screen.findByText('No notifications yet')).toBeTruthy()
    } finally {
      spy.mockRestore()
    }
  })

  it('does not render an external notification destination as a link', async () => {
    mocks.response = {
      data: [{
        id: 'unsafe-link', type: 'system', title: 'Unsafe destination',
        message: null, link: 'https://example.com/redirect', is_read: false,
        created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    const notice = await screen.findByText('Unsafe destination')
    expect(notice.closest('a')).toBeNull()
  })

  it('allows notification links to internal application routes', async () => {
    mocks.response = {
      data: [{
        id: 'internal-link', type: 'system', title: 'Open task',
        message: null, link: '/app/tasks', is_read: false,
        created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    const notice = await screen.findByText('Open task')
    expect(notice.closest('a')?.getAttribute('href')).toBe('/app/tasks')
  })

  it('clears an old recipient load error when switching to a healthy recipient', async () => {
    mocks.response = { data: [], error: new Error('first account unavailable') }
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      const view = render(<MemoryRouter><NotificationBell /></MemoryRouter>)
      fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
      expect(await screen.findByRole('alert')).toBeTruthy()

      mocks.staff = { id: 'staff-2', user_id: 'user-2', business_id: 'business-2' }
      mocks.response = { data: [], error: null }
      view.rerender(<MemoryRouter><NotificationBell /></MemoryRouter>)
      await waitFor(() => expect(screen.getByText('No notifications yet')).toBeTruthy())
      expect(screen.queryByRole('alert')).toBeNull()
      expect(mocks.query).toHaveBeenCalledWith('staff_id.eq.staff-2,user_id.eq.user-2')
    } finally {
      spy.mockRestore()
    }
  })

  it('does not write again when clicking an already-read notification', async () => {
    mocks.response = {
      data: [{
        id: 'read-already', type: 'system', title: 'Already read',
        message: null, link: null, is_read: true, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    render(<MemoryRouter><NotificationBell /></MemoryRouter>)
    fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
    fireEvent.click(await screen.findByText('Already read'))
    expect(mocks.write).not.toHaveBeenCalled()
  })

  it('restores unread status when mark-all fails', async () => {
    mocks.response = {
      data: [{
        id: 'bulk-rollback', type: 'system', title: 'Bulk read rollback',
        message: null, link: null, is_read: false, created_at: '2026-10-20T12:00:00Z',
      }],
      error: null,
    }
    mocks.write.mockRejectedValue(new Error('bulk offline'))
    const spy = vi.spyOn(console, 'error').mockImplementation(() => undefined)
    try {
      render(<MemoryRouter><NotificationBell /></MemoryRouter>)
      fireEvent.click(screen.getByRole('button', { name: /Notifications/ }))
      await screen.findByText('Bulk read rollback')
      fireEvent.click(screen.getByRole('button', { name: 'Mark all read' }))
      await waitFor(() => expect(spy).toHaveBeenCalledWith(
        'Failed to mark all as read:',
        expect.any(Error),
      ))
      expect(screen.getByRole('button', { name: /1 unread/ })).toBeTruthy()
    } finally {
      spy.mockRestore()
    }
  })

})
