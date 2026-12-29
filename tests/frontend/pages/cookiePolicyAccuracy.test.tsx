import { describe, expect, it } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import CookiePolicy from '../../../src/pages/CookiePolicy'

describe('Cookie Policy disclosure accuracy', () => {
  it('describes the implemented consent categories without inventing cookie inventories or expiry periods', () => {
    render(
      <MemoryRouter>
        <CookiePolicy />
      </MemoryRouter>,
    )

    expect(screen.getByRole('heading', { name: /Consent Categories and Technologies/ })).toBeTruthy()
    expect(screen.getByText(/Analytics and marketing are off by default/)).toBeTruthy()
    expect(screen.getByText(/The functional preference is recorded by the panel/)).toBeTruthy()
    expect(screen.getByRole('heading', { name: 'Cookie and Storage Duration' })).toBeTruthy()
    expect(screen.getByText(/We do not state one retention period for all cookies or browser storage/)).toBeTruthy()
    expect(screen.queryByText(/A\/B testing/i)).toBeNull()
    expect(screen.queryByText(/30 days to 2 years/i)).toBeNull()
  })

  it('keeps a working control for reopening cookie preferences', () => {
    render(
      <MemoryRouter>
        <CookiePolicy />
      </MemoryRouter>,
    )

    expect(screen.getByRole('button', { name: 'Manage cookie preferences' })).toBeTruthy()
  })
})
