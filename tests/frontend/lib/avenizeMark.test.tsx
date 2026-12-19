import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'
import { AvenizeMotif } from '../../../src/components/AvenizeMotif'

describe('AvenizeMark', () => {
  it('renders the approved lowercase wordmark as connected vector artwork', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="avenize" />)
    const wordmark = container.querySelector('[data-avenize-wordmark="true"]')
    const svg = container.querySelector('svg')

    expect(wordmark).toHaveAttribute('aria-label', 'avenize')
    // Real artwork, not a typographic lockup: a path, and no text element.
    expect(svg).not.toBeNull()
    expect(svg?.querySelector('path')?.getAttribute('d')?.length ?? 0).toBeGreaterThan(200)
    expect(svg?.querySelector('text')).toBeNull()
    expect(svg).toHaveAttribute('data-avenize-wordmark-artwork', 'connected')
  })

  it('keeps the compatibility variant single-colour', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const wordmark = container.querySelector('[data-avenize-wordmark="true"]')

    expect(wordmark).toHaveAttribute('data-variant', 'mono')
    // One colour only: the artwork inherits currentColor and declares no fill palette.
    const svg = container.querySelector('svg')
    expect(svg?.querySelector('g')?.getAttribute('stroke')).toBe('currentColor')
    expect(container.innerHTML).not.toMatch(/#[0-9a-fA-F]{6}/)
  })
})

describe('AvenizeMotif', () => {
  it.each(['owner', 'invite', 'return', 'progress'] as const)('renders the %s pathway motif', (variant) => {
    const { container } = render(<AvenizeMotif variant={variant} />)
    const motif = container.querySelector('[data-avenize-motif]')

    expect(motif).toHaveAttribute('data-avenize-motif', variant)
    expect(motif?.querySelectorAll('.av-motif__tracks path').length).toBeGreaterThan(0)
    expect(motif).toHaveAttribute('aria-hidden', 'true')
  })
})
