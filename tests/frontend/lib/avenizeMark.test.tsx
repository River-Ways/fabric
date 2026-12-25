import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('avenize wordmark', () => {
  it('renders the canonical lowercase text-only wordmark', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 220 48')
    expect(svg).toHaveAttribute('width', '220.8')
    expect(svg).toHaveAttribute('height', '48')
    expect(svg?.querySelector('text')).toHaveTextContent('avenize')
    expect(svg?.querySelectorAll('path')).toHaveLength(0)
    expect(svg?.querySelector('linearGradient')).toBeNull()
    expect(svg?.querySelector('title')).toHaveTextContent('avenize')
  })

  it('supports a monochrome wordmark without adding a symbol', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const text = container.querySelector('svg text')
    expect(text).toHaveAttribute('fill', 'currentColor')
    expect(text).toHaveTextContent('avenize')
    expect(container.querySelector('svg path')).toBeNull()
  })
})
