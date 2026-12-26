import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the canonical lowercase text-only wordmark', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const wordmark = container.querySelector('span.avenize-wordmark')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveAttribute('aria-label', 'Avenize')
    expect(wordmark).toHaveStyle({ fontSize: '27.84px', textTransform: 'lowercase' })
    expect(container.querySelector('svg')).toBeNull()
  })

  it('supports a monochrome wordmark using the surrounding text color', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const wordmark = container.querySelector('span.avenize-wordmark')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark?.getAttribute('style')).toContain('color: currentColor')
    expect(container.querySelector('svg')).toBeNull()
  })
})
