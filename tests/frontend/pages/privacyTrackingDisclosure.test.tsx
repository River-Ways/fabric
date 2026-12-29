import { describe, expect, it } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import Privacy from '../../../src/pages/Privacy'

describe('Privacy Policy tracking disclosure', () => {
  it('describes optional tracking in line with the consent implementation', () => {
    render(
      <MemoryRouter>
        <Privacy />
      </MemoryRouter>,
    )

    expect(screen.getByRole('heading', { name: 'Cookies and Tracking' })).toBeTruthy()
    expect(screen.getByText(/Optional analytics and marketing technologies are controlled through the cookie preference panel/)).toBeTruthy()
    expect(screen.getByText(/Analytics technologies are loaded only after analytics consent/)).toBeTruthy()
    expect(screen.getByText(/Meta Pixel is used only when a pixel is configured for the deployment and marketing consent is recorded/)).toBeTruthy()
    expect(screen.getByRole('link', { name: /Cookie Policy and preference controls/ }).getAttribute('href')).toBe('/cookies')
  })
})
