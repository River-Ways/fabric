import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the lowercase connected wordmark, not a standalone symbol', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="avenize" />)
    const svg = container.querySelector('svg')
    expect(svg).toHaveAttribute('viewBox', '0 0 260 64')
    expect(svg).toHaveAttribute('height', '48')
    expect(svg?.querySelector('text')).toHaveTextContent('avenize')
    expect(svg?.querySelectorAll('path')).toHaveLength(0)
    expect(svg?.querySelector('linearGradient')).toBeNull()
    expect(svg?.querySelector('text')).toHaveAttribute('fill', 'var(--av-color-forest, #12372A)')
    expect(svg?.querySelector('title')).toHaveTextContent('avenize')
  })

  it('supports a monochrome connected wordmark', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    expect(container.querySelector('svg text')).toHaveAttribute('fill', 'currentColor')
    expect(container.querySelector('svg text')).toHaveTextContent('avenize')
    expect(container.querySelector('linearGradient')).toBeNull()
  })
})
