import { describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import SignupEntryChoice from '../../../src/components/SignupEntryChoice'

describe('SignupEntryChoice', () => {
  it('offers distinct paths without assigning roles', () => {
    render(
      <MemoryRouter>
        <SignupEntryChoice onCreateWorkspace={vi.fn()} />
      </MemoryRouter>,
    )

    expect(screen.getByRole('heading', { name: 'What brings you to Avenize?' })).toBeTruthy()
    expect(screen.getByRole('button', { name: /Set up a workspace/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /Join my organization/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /Continue to my workspace/ })).toBeTruthy()
    expect(screen.getByRole('button', { name: /I’m still exploring/ })).toBeTruthy()
  })

  it('sends new workspace creators into the existing secure setup flow', () => {
    const onCreateWorkspace = vi.fn()
    render(
      <MemoryRouter>
        <SignupEntryChoice onCreateWorkspace={onCreateWorkspace} />
      </MemoryRouter>,
    )

    fireEvent.click(screen.getByRole('button', { name: /Set up a workspace/ }))
    expect(onCreateWorkspace).not.toHaveBeenCalled()
    fireEvent.click(screen.getByRole('button', { name: /6–15 people/ }))
    fireEvent.click(screen.getByRole('button', { name: /Win and manage more customers/ }))
    fireEvent.click(screen.getByRole('button', { name: /Continue to account setup/ }))
    expect(onCreateWorkspace).toHaveBeenCalledWith({ teamSize: '6-15', firstWin: 'sales' })
  })

  it('explains that organization access comes from an invitation and membership', () => {
    render(
      <MemoryRouter>
        <SignupEntryChoice onCreateWorkspace={vi.fn()} />
      </MemoryRouter>,
    )

    fireEvent.click(screen.getByRole('button', { name: /Join my organization/ }))
    expect(screen.getByRole('heading', { name: 'Your organization sets your access.' })).toBeTruthy()
    expect(screen.getByText(/Open the invitation link sent by your organization/)).toBeTruthy()
    expect(screen.getByText(/Choosing a role here never grants access by itself/)).toBeTruthy()
    expect(screen.getByRole('link', { name: /I already have an account/ }).getAttribute('href')).toBe('/login')
  })

  it('offers a returning member a direct sign-in path', () => {
    render(
      <MemoryRouter>
        <SignupEntryChoice onCreateWorkspace={vi.fn()} />
      </MemoryRouter>,
    )

    fireEvent.click(screen.getByRole('button', { name: /Continue to my workspace/ }))
    expect(screen.getByRole('heading', { name: 'Your work is waiting.' })).toBeTruthy()
    expect(screen.getByRole('link', { name: /Sign in/ }).getAttribute('href')).toBe('/login')
  })
})
