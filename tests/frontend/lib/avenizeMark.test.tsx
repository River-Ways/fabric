import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the approved dark-background artwork accessibly', () => {
    const { container } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('viewBox', '0 0 1024 1024')
    expect(svg).toHaveAttribute('width', '48')
    expect(svg).toHaveAttribute('height', '48')
    expect(svg).toHaveAttribute('data-variant', 'dark')
    expect(svg?.querySelector('image')).toHaveAttribute('href', '/brand/avenize-mark-dark.jpg')
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('renders the approved light-background artwork when requested', () => {
    const { container } = render(<AvenizeMark variant="light" />)
    const svg = container.querySelector('svg')

    expect(svg).toHaveAttribute('data-variant', 'light')
    expect(svg?.querySelector('image')).toHaveAttribute('href', '/brand/avenize-mark-light.jpg')
  })
})
