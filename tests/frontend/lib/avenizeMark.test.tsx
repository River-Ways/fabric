import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the approved lowercase a wave app mark', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 1024 1024')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg?.querySelector('image')).toHaveAttribute('href', '/brand/avenize-mark-dark.svg')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('supports the parchment-background mark variant', () => {
    const { container } = render(<AvenizeMark variant="light" />)
    expect(container.querySelector('svg image')).toHaveAttribute('href', '/brand/avenize-mark-light.svg')
  })
})
