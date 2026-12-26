import { render } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AvenizeMark } from '../../../src/components/AvenizeMark'

describe('AvenizeMark', () => {
  it('renders the approved lowercase text-only wordmark', () => {
    const { container, getByRole } = render(<AvenizeMark size={48} aria-label="Avenize" />)
    const wordmark = getByRole('img', { name: 'Avenize' })

    expect(wordmark.tagName).toBe('SPAN')
    expect(wordmark).toHaveTextContent('avenize')
    expect(wordmark).toHaveStyle({ textTransform: 'lowercase' })
    expect(container.querySelector('svg')).toBeNull()
    expect(container.querySelector('path')).toBeNull()
  })

  it('supports a monochrome text wordmark', () => {
    const { getByText } = render(<AvenizeMark variant="mono">ignored</AvenizeMark>)
    expect((getByText('avenize') as HTMLElement).style.color).toBe('currentcolor')
  })
})
