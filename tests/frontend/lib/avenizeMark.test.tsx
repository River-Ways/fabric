import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('Avenize wordmark', () => {
  it('renders the lowercase text-only wordmark at the requested scale', () => {
    const { container, getByText } = render(<AvenizeMark size={48} aria-label="avenize" />)
    const wordmark = getByText('avenize')

    expect(wordmark.tagName).toBe('SPAN')
    expect(wordmark).toHaveAttribute('aria-label', 'avenize')
    expect(wordmark).toHaveAttribute('data-avenize-wordmark', 'true')
    expect(wordmark).toHaveAttribute('data-variant', 'brand')
    expect(wordmark).toHaveStyle({ fontSize: '26.4px' })
    expect(container.querySelector('svg')).toBeNull()
    expect(container.querySelector('path')).toBeNull()
  })

  it('keeps the monochrome variant text-only', () => {
    const { container, getByText } = render(<AvenizeMark variant="mono" />)
    expect(getByText('avenize')).toHaveAttribute('data-variant', 'mono')
    expect(container.querySelector('svg')).toBeNull()
  })
})
