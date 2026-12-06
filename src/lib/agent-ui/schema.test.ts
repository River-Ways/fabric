import { describe, expect, it } from 'vitest'
import { parseAgentSurface } from './schema'

describe('parseAgentSurface', () => {
  it('accepts a bounded native surface', () => {
    expect(parseAgentSurface({
      version: 1,
      title: 'Cash flow',
      description: 'A read-only summary',
      nodes: [
        { type: 'text', id: 'intro', text: 'Review this week', tone: 'muted' },
        { type: 'metric', id: 'inflow', label: 'Money in', value: '₦250,000' },
        { type: 'action', id: 'open', label: 'Open report', actionId: 'reports.open' },
      ],
    })).toMatchObject({ version: 1, title: 'Cash flow', nodes: [{ type: 'text' }, { type: 'metric' }, { type: 'action' }] })
  })

  it.each([
    { version: 2, title: 'Unsupported', nodes: [] },
    { version: 1, title: '', nodes: [] },
    { version: 1, title: 'Too many', nodes: Array.from({ length: 25 }, (_, i) => ({ type: 'text', id: String(i), text: 'x' })) },
    { version: 1, title: 'Unknown node', nodes: [{ type: 'html', id: 'x', html: '<script />' }] },
    { version: 1, title: 'Duplicate IDs', nodes: [{ type: 'text', id: 'x', text: 'one' }, { type: 'text', id: 'x', text: 'two' }] },
    { version: 1, title: 'Invalid action', nodes: [{ type: 'action', id: 'x', label: 'Run', actionId: '' }] },
  ])('rejects invalid or unsafe input %#', input => {
    expect(parseAgentSurface(input)).toBeNull()
  })
})
