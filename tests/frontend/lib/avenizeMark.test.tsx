import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the canonical layered structural geometry', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 64 64')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg?.querySelectorAll('path')).toHaveLength(3)
    expect(svg?.querySelector('linearGradient')).toBeNull()
    expect(svg?.querySelectorAll('path')[0]).toHaveAttribute('fill', 'var(--av-mark-obsidian)')
    expect(svg?.querySelectorAll('path')[1]).toHaveAttribute('fill', 'var(--av-mark-lime)')
    expect(svg?.querySelectorAll('path')[2]).toHaveAttribute('fill', 'var(--av-mark-obsidian)')
    expect(svg).toHaveAttribute('focusable', 'false')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('supports a monochrome product mark', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    expect(container.querySelectorAll('svg path')).toHaveLength(3)
    expect(container.querySelectorAll('svg path')[0]).toHaveAttribute('fill', 'currentColor')
    expect(container.querySelector('linearGradient')).toBeNull()
  })
})
