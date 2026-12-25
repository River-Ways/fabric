import { describe, expect, it } from 'vitest'
import { buildRelationshipHistory } from '../../../src/components/CRMRelationshipHistory'

describe('buildRelationshipHistory', () => {
  it('orders contact, deal and invoice record events newest first with explicit sources', () => {
    const entries = buildRelationshipHistory(
      {
        id: 'contact-1',
        company: 'Northwind',
        created_at: '2026-01-01T09:00:00.000Z',
        updated_at: '2026-01-01T09:00:00.000Z',
      },
      [{
        id: 'deal-1',
        title: 'Annual service',
        stage: 'proposal',
        value: 250000,
        created_at: '2026-01-02T09:00:00.000Z',
        updated_at: '2026-01-04T09:00:00.000Z',
      }],
      [{
        id: 'invoice-1',
        status: 'sent',
        total: 125000,
        due_date: '2026-01-12',
        updated_at: '2026-01-05T09:00:00.000Z',
      }],
    )

    expect(entries.map(entry => entry.source)).toEqual(['Invoice', 'Deal', 'Deal', 'Contact'])
    expect(entries[0].title).toBe('Invoice record updated')
    expect(entries[1].title).toBe('Annual service updated')
    expect(entries[2].title).toBe('Annual service')
    expect(entries[3].title).toBe('Contact added')
  })

  it('does not invent an update event when created and updated timestamps are the same', () => {
    const entries = buildRelationshipHistory(
      { id: 'contact-2', created_at: '2026-01-01T09:00:00.000Z', updated_at: '2026-01-01T09:00:00.000Z' },
      [],
      [],
    )
    expect(entries).toHaveLength(1)
    expect(entries[0].title).toBe('Contact added')
  })
})
