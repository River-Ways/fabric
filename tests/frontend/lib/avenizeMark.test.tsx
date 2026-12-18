import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'
import { AvenizeMotif } from '../../../src/components/AvenizeMotif'

describe('AvenizeMark', () => {
  it('renders the approved lowercase wordmark without a separate symbol', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const wordmark = container.querySelector('[data-avenize-wordmark="true"]')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveAttribute('aria-label', 'Avenize')
    expect(wordmark).toHaveStyle({ fontSize: '30.72px' })
    expect(container.querySelector('svg')).toBeNull()
  })

  it('keeps the compatibility variant single-colour', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const wordmark = container.querySelector('[data-avenize-wordmark="true"]')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveAttribute('data-variant', 'mono')
    expect(container.querySelector('svg')).toBeNull()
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
