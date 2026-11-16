declare const __AVENIZE_BUILD_ID__: string

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { useAuth } from '../../../src/lib/AuthContext'
import UpdateNotice from '../../../src/components/UpdateNotice'

vi.mock('../../../src/lib/AuthContext', () => ({ useAuth: vi.fn() }))

const mockedUseAuth = vi.mocked(useAuth)
const currentBuild = __AVENIZE_BUILD_ID__

function renderNotice() {
  return render(<MemoryRouter><UpdateNotice /></MemoryRouter>)
}

describe('non-disruptive app updates', () => {
  beforeEach(() => {
    mockedUseAuth.mockReturnValue({ session: null } as unknown as ReturnType<typeof useAuth>)
    vi.stubGlobal('fetch', vi.fn())
  })

  afterEach(() => {
    cleanup()
    vi.unstubAllGlobals()
    vi.clearAllMocks()
  })

  it('does not poll while the visitor is signed out', () => {
    renderNotice()
    expect(fetch).not.toHaveBeenCalled()
  })

  it('does not announce an update when the active build matches', async () => {
    mockedUseAuth.mockReturnValue({ session: { user: { id: 'member-1' } } } as unknown as ReturnType<typeof useAuth>)
    vi.mocked(fetch).mockResolvedValue({ ok: true, json: async () => ({ buildId: currentBuild }) } as Response)

    renderNotice()
    await waitFor(() => expect(fetch).toHaveBeenCalledWith('/build-info.json', expect.objectContaining({
      cache: 'no-store',
      credentials: 'same-origin',
    })))
    expect(screen.queryByRole('status')).toBeNull()
  })

  it('announces a newer build without automatically reloading the active session', async () => {
    mockedUseAuth.mockReturnValue({ session: { user: { id: 'member-1' } } } as unknown as ReturnType<typeof useAuth>)
    vi.mocked(fetch).mockResolvedValue({ ok: true, json: async () => ({ buildId: 'new-release-sha' }) } as Response)

    renderNotice()
    expect(await screen.findByRole('status')).toHaveTextContent('Avenize has been updated')
    expect(screen.getByRole('button', { name: 'Refresh now' })).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Later' })).toBeInTheDocument()
  })

  it('lets the user dismiss the notice and continue their current session', async () => {
    mockedUseAuth.mockReturnValue({ session: { user: { id: 'member-1' } } } as unknown as ReturnType<typeof useAuth>)
    vi.mocked(fetch).mockResolvedValue({ ok: true, json: async () => ({ buildId: 'new-release-sha' }) } as Response)

    renderNotice()
    fireEvent.click(await screen.findByRole('button', { name: 'Later' }))
    expect(screen.queryByRole('status')).toBeNull()
  })

  it('ignores an unsuccessful version probe', async () => {
    mockedUseAuth.mockReturnValue({ session: { user: { id: 'member-1' } } } as unknown as ReturnType<typeof useAuth>)
    vi.mocked(fetch).mockResolvedValue({ ok: false } as Response)

    renderNotice()
    await waitFor(() => expect(fetch).toHaveBeenCalled())
    expect(screen.queryByRole('status')).toBeNull()
  })
})
