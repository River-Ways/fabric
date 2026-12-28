import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark secondary primitive', () => {
  it('renders an accessible, sized secondary-mark primitive without certifying artwork geometry', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toBeInTheDocument()
    expect(svg).toHaveAttribute('width', '48')
    expect(svg).toHaveAttribute('height', '48')
    expect(svg).toHaveAttribute('role', 'img')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('supports a monochrome rendering mode for compact contexts', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const svg = container.querySelector('svg')
    expect(svg).toBeInTheDocument()
    expect(svg?.querySelector('path')).toHaveAttribute('fill', 'currentColor')
  })
})
