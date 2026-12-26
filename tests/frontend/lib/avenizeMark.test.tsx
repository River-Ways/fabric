import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark compatibility wordmark', () => {
  it('renders the lowercase text-only Avenize wordmark', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const wordmark = container.querySelector('span.avenize-wordmark')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveAttribute('aria-label', 'Avenize')
    expect(wordmark).toHaveStyle({ fontFamily: 'var(--av-font-display)' })
    expect(container.querySelector('svg')).toBeNull()
  })

  it('supports a monochrome wordmark using the surrounding text colour', () => {
    const { container } = render(<AvenizeMark variant="mono" style={{ color: 'rgb(255, 255, 255)' }} />)
    const wordmark = container.querySelector('span.avenize-wordmark')

    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveStyle({ color: 'rgb(255, 255, 255)' })
    expect(container.querySelector('svg')).toBeNull()
  })
})
