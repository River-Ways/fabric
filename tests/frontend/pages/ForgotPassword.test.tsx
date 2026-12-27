import { beforeEach, describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'

const { resetPasswordForEmail } = vi.hoisted(() => ({
  resetPasswordForEmail: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { resetPasswordForEmail } },
}))

import ForgotPassword from '../../../src/pages/ForgotPassword'

describe('password recovery request', () => {
  beforeEach(() => {
    resetPasswordForEmail.mockReset()
    resetPasswordForEmail.mockResolvedValue({ data: {}, error: null })
  })

  it('shows a recoverable error and clears loading when the request rejects', async () => {
    resetPasswordForEmail.mockRejectedValueOnce(new Error('Network request failed'))
    render(
      <MemoryRouter>
        <ForgotPassword />
      </MemoryRouter>,
    )

    fireEvent.change(screen.getByPlaceholderText(/enter your email/i), {
      target: { value: 'owner@example.test' },
    })
    fireEvent.click(screen.getByRole('button', { name: /send reset link/i }))

    expect(await screen.findByText('Network request failed')).toBeTruthy()
    expect(screen.getByRole('button', { name: /send reset link/i })).toBeEnabled()
  })

  it('returns the recovery email to the same origin that started the request', async () => {
    const origin = window.location.origin
    render(
      <MemoryRouter>
        <ForgotPassword />
      </MemoryRouter>,
    )

    fireEvent.change(screen.getByPlaceholderText(/enter your email/i), {
      target: { value: 'owner@example.test' },
    })
    fireEvent.click(screen.getByRole('button', { name: /send reset link/i }))

    await waitFor(() => {
      expect(resetPasswordForEmail).toHaveBeenCalledWith('owner@example.test', {
        redirectTo: `${origin}/auth/callback?type=recovery`,
      })
    })
    expect(screen.getByText(/check your email/i)).toBeTruthy()
  })
})
