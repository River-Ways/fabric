import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('uses the supplied four-part master artwork without reconstructing its geometry', () => {
    const { container } = render(<AvenizeMark size={48} variant="brand" aria-label="Avenize" />)
    const svg = container.querySelector('svg')
    const master = svg?.querySelector('image')

    expect(svg).toHaveAttribute('viewBox', '0 0 64 64')
    expect(svg).toHaveAttribute('width', '48')
    expect(master).toHaveAttribute('href', '/brand/avenize-master-mark.png')
    expect(master).toHaveAttribute('preserveAspectRatio', 'xMidYMid meet')
    expect(svg?.querySelectorAll('path')).toHaveLength(0)
    expect(svg?.querySelector('title')).toHaveTextContent('Avenize')
  })

  it('defaults to the high-contrast monochrome mark on light surfaces', () => {
    const { container } = render(<AvenizeMark />)
    expect(container.querySelector('svg')).toHaveClass('avenize-brand-mark--mono')
  })

  it('supports a monochrome variant without changing the master geometry', () => {
    const { container } = render(<AvenizeMark variant="mono" />)
    const svg = container.querySelector('svg')
    const master = svg?.querySelector('image')

    expect(svg).toHaveClass('avenize-brand-mark--mono')
    expect(master).toHaveAttribute('href', '/brand/avenize-master-mark.png')
    expect(master?.getAttribute('style')).toContain('var(--av-mark-filter')
  })
})
