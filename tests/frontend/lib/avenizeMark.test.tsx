import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark wordmark', () => {
  it('renders the canonical lowercase text-only wordmark', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    expect(container.querySelector('svg')).toBeNull()
    expect(container.querySelector('span')).toHaveTextContent('avenize')
    expect(container.querySelector('span')).toHaveAttribute('aria-label', 'Avenize')
  })

  it('does not render a symbol, monogram or gradient for any variant', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    expect(container.querySelector('svg, img, canvas')).toBeNull()
    expect(container.textContent).toBe('avenize')
  })
})
