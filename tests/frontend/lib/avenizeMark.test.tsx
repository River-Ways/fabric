import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the canonical forest-background app mark by default', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 1024 1024')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg).toHaveAttribute('height', '48')
    expect(svg).toHaveAttribute('role', 'img')
    expect(svg?.querySelector('image')).toHaveAttribute('href', '/brand/avenize-mark-dark.svg')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
    expect(svg?.querySelectorAll('path')).toHaveLength(0)
  })

  it('selects the approved parchment-background asset for light placement', () => {
    const { container } = render(<AvenizeMark variant="light" aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 1024 1024')
    expect(svg?.querySelector('image')).toHaveAttribute('href', '/brand/avenize-mark-light.svg')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('keeps the explicit dark variant on the forest-background asset', () => {
    const { container } = render(<AvenizeMark variant="dark" />)
    expect(container.querySelector('svg image')).toHaveAttribute('href', '/brand/avenize-mark-dark.svg')
    expect(container.querySelector('svg')).toHaveAttribute('aria-hidden', 'true')
  })
})
