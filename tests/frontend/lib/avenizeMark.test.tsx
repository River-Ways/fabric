import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the Business Architecture geometry', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 64 64')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg?.querySelectorAll('path')).toHaveLength(4)
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('supports a monochrome product mark', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    expect(container.querySelector('svg path')).toHaveAttribute('fill', 'currentColor')
    expect(container.querySelectorAll('svg path')).toHaveLength(4)
  })
})
