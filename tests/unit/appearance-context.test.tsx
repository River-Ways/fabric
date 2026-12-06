import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { AppearanceProvider, useAppearance } from '../../src/lib/AppearanceContext'

const authState = vi.hoisted(() => ({ userId: 'appearance-user-1' }))
vi.mock('../../src/lib/AuthContext', () => ({
  useAuth: () => ({ session: { user: { id: authState.userId } } }),
}))

function AppearanceProbe() {
  const { accent, reduceMotion, theme, setAccent, setReduceMotion, setTheme, resetAppearance } = useAppearance()
  return (
    <div>
      <output data-testid="theme">{theme}</output>
      <output data-testid="accent">{accent}</output>
      <output data-testid="motion">{String(reduceMotion)}</output>
      <button onClick={() => setTheme('dark')}>Choose dark</button>
      <button onClick={() => setTheme('light')}>Choose light</button>
      <button onClick={() => setTheme('workspace')}>Return to workspace theme</button>
      <button onClick={() => setAccent('violet')}>Choose violet</button>
      <button onClick={() => setReduceMotion(true)}>Reduce motion</button>
      <button onClick={resetAppearance}>Reset appearance</button>
    </div>
  )
}

function renderAppearance() {
  return render(<AppearanceProvider><AppearanceProbe /></AppearanceProvider>)
}

describe('AppearanceProvider', () => {
  beforeEach(() => {
    localStorage.clear()
    authState.userId = 'appearance-user-1'
    document.documentElement.className = ''
    delete document.documentElement.dataset.userTheme
    delete document.documentElement.dataset.brandTheme
    delete document.documentElement.dataset.appearanceTheme
  })

  it('loads and persists personal appearance preferences for the signed-in user', async () => {
    localStorage.setItem('avenize.appearance.appearance-user-1', JSON.stringify({
      accent: 'blue',
      reduceMotion: false,
      theme: 'light',
    }))

    renderAppearance()
    await waitFor(() => expect(screen.getByTestId('theme')).toHaveTextContent('light'))
    expect(screen.getByTestId('accent')).toHaveTextContent('blue')

    fireEvent.click(screen.getByRole('button', { name: 'Choose dark' }))
    fireEvent.click(screen.getByRole('button', { name: 'Choose violet' }))
    fireEvent.click(screen.getByRole('button', { name: 'Reduce motion' }))

    await waitFor(() => {
      expect(JSON.parse(localStorage.getItem('avenize.appearance.appearance-user-1') || '{}')).toEqual({
        accent: 'violet',
        reduceMotion: true,
        theme: 'dark',
      })
    })
    expect(document.documentElement.dataset.userTheme).toBe('dark')
    expect(document.documentElement.dataset.userMotion).toBe('reduced')
  })

  it('does not carry one account preferences into another account on switch', async () => {
    localStorage.setItem('avenize.appearance.appearance-user-1', JSON.stringify({
      accent: 'rose',
      reduceMotion: true,
      theme: 'dark',
    }))
    localStorage.setItem('avenize.appearance.appearance-user-2', JSON.stringify({
      accent: 'orange',
      reduceMotion: false,
      theme: 'light',
    }))

    const view = renderAppearance()
    await waitFor(() => expect(screen.getByTestId('theme')).toHaveTextContent('dark'))

    authState.userId = 'appearance-user-2'
    view.rerender(<AppearanceProvider><AppearanceProbe /></AppearanceProvider>)

    await waitFor(() => {
      expect(screen.getByTestId('theme')).toHaveTextContent('light')
      expect(screen.getByTestId('accent')).toHaveTextContent('orange')
      expect(screen.getByTestId('motion')).toHaveTextContent('false')
    })
    expect(JSON.parse(localStorage.getItem('avenize.appearance.appearance-user-2') || '{}')).toEqual({
      accent: 'orange',
      reduceMotion: false,
      theme: 'light',
    })
  })

  it('inherits the workspace theme by default and can return to it after an override', async () => {
    document.documentElement.dataset.brandTheme = 'dark'
    renderAppearance()

    await waitFor(() => expect(screen.getByTestId('theme')).toHaveTextContent('workspace'))
    expect(document.documentElement).toHaveClass('dark')

    fireEvent.click(screen.getByRole('button', { name: 'Choose light' }))
    await waitFor(() => expect(document.documentElement).not.toHaveClass('dark'))

    fireEvent.click(screen.getByRole('button', { name: 'Return to workspace theme' }))
    await waitFor(() => expect(document.documentElement).toHaveClass('dark'))
  })

  it('announces appearance changes so workspace brand tokens can be recalculated', async () => {
    const onAppearanceChange = vi.fn()
    window.addEventListener('avenize:appearance-change', onAppearanceChange)
    try {
      renderAppearance()
      await waitFor(() => expect(onAppearanceChange).toHaveBeenCalled())
      onAppearanceChange.mockClear()

      fireEvent.click(screen.getByRole('button', { name: 'Choose dark' }))
      await waitFor(() => expect(onAppearanceChange).toHaveBeenCalled())
      expect(document.documentElement).toHaveAttribute('data-user-theme', 'dark')
    } finally {
      window.removeEventListener('avenize:appearance-change', onAppearanceChange)
    }
  })

  it('resets only the current user preferences to defaults', async () => {
    localStorage.setItem('avenize.appearance.appearance-user-1', JSON.stringify({
      accent: 'violet',
      reduceMotion: true,
      theme: 'dark',
    }))
    localStorage.setItem('avenize.appearance.appearance-user-2', JSON.stringify({
      accent: 'rose',
      reduceMotion: false,
      theme: 'light',
    }))

    renderAppearance()
    await waitFor(() => expect(screen.getByTestId('theme')).toHaveTextContent('dark'))
    fireEvent.click(screen.getByRole('button', { name: 'Reset appearance' }))

    await waitFor(() => {
      expect(screen.getByTestId('theme')).toHaveTextContent('workspace')
      expect(screen.getByTestId('accent')).toHaveTextContent('lime')
      expect(screen.getByTestId('motion')).toHaveTextContent('false')
    })
    expect(JSON.parse(localStorage.getItem('avenize.appearance.appearance-user-1') || '{}')).toEqual({
      accent: 'lime',
      reduceMotion: false,
      theme: 'workspace',
    })
    expect(JSON.parse(localStorage.getItem('avenize.appearance.appearance-user-2') || '{}')).toEqual({
      accent: 'rose',
      reduceMotion: false,
      theme: 'light',
    })
  })
})
