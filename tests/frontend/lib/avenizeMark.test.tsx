import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the canonical four-part structural geometry', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 100 100')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg?.querySelectorAll('path')).toHaveLength(4)
    expect(svg?.querySelector('linearGradient')).toBeNull()
    expect(svg?.querySelector('rect')).toHaveAttribute('fill', 'var(--av-mark-obsidian)')
    expect(svg?.querySelector('path')).toHaveAttribute('fill', 'var(--av-mark-lime)')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('supports a monochrome product mark', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    expect(container.querySelectorAll('svg path')).toHaveLength(4)
    expect(container.querySelectorAll('svg path')[0]).toHaveAttribute('fill', 'currentColor')
    expect(container.querySelector('linearGradient')).toBeNull()
  })
})

