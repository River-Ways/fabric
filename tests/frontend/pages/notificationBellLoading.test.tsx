import { describe, expect, it, vi, beforeEach } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const mocks = vi.hoisted(() => ({
  staff: { id: 'staff-1', user_id: 'user-1', business_id: 'business-1' } as { id: string; user_id: string; business_id: string } | null,
  response: { data: [] as unknown[], error: null as Error | null },
  query: vi.fn(),
}))

vi.mock('../../../src/lib/AuthContext', () => ({
  useAuth: () => ({ staff: mocks.staff }),
}))

vi.mock('../../../src/lib/supabase', () => {
  const chain: Record<string, unknown> = {}
  chain.select = () => chain
  chain.or = (filter: string) => { mocks.query(filter); return chain }
  chain.order = () => chain
  chain.limit = async () => mocks.response
  return {
    supabase: {
      from: () => chain,
      channel: () => ({
        on: () => ({ subscribe: () => undefined }),
      }),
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
})
