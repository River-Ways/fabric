import { describe, it, expect } from 'vitest'
import { groupConnectedRecords, humanizeRelationship } from '../../../src/components/ConnectedRecords'
import type { ConnectedRecord } from '../../../src/lib/businessOS'

// The relationship graph is populated by the event bus and was previously read
// by nobody (fetchRelationships had zero callers). These lock the presentation
// contract of the surface that now reads it, so a future refactor cannot
// silently regress it into showing duplicate rows or raw ids.

function rec(partial: Partial<ConnectedRecord> & { entity_id: string }): ConnectedRecord {
  return {
    entity_type: 'customer',
    title: 'Someone',
    subtitle: null,
    relationship: null,
    depth: 1,
    ...partial,
  }
}

describe('humanizeRelationship', () => {
  it('turns a snake_case label into readable words', () => {
    expect(humanizeRelationship('created_invoice')).toBe('created invoice')
    expect(humanizeRelationship('for_customer')).toBe('for customer')
    expect(humanizeRelationship('owned_by')).toBe('owned by')
  })

  it('returns null rather than an empty string when there is no label', () => {
    // A missing label must render as nothing, not as a stray separator.
    expect(humanizeRelationship(null)).toBeNull()
    expect(humanizeRelationship('')).toBeNull()
    expect(humanizeRelationship('   ')).toBeNull()
  })
})

describe('groupConnectedRecords', () => {
  it('groups by entity type', () => {
    const groups = groupConnectedRecords([
      rec({ entity_id: 'a', entity_type: 'customer', title: 'Cust' }),
      rec({ entity_id: 'b', entity_type: 'invoice', title: 'INV-1' }),
      rec({ entity_id: 'c', entity_type: 'invoice', title: 'INV-2' }),
    ])
    const byType = Object.fromEntries(groups.map(g => [g.type, g.items.length]))
    expect(byType).toEqual({ customer: 1, invoice: 2 })
  })

  it('dedupes a record reachable by more than one path', () => {
    // recursive_neighbors can return the same target via two paths; the panel
    // must show it once, not twice.
    const groups = groupConnectedRecords([
      rec({ entity_id: 'dup', entity_type: 'invoice', title: 'INV-1', depth: 1 }),
      rec({ entity_id: 'dup', entity_type: 'invoice', title: 'INV-1', depth: 2 }),
    ])
    expect(groups).toHaveLength(1)
    expect(groups[0].items).toHaveLength(1)
  })

  it('orders the shallowest connection first', () => {
    const groups = groupConnectedRecords([
      rec({ entity_id: 'far', entity_type: 'task', depth: 3 }),
      rec({ entity_id: 'near', entity_type: 'task', depth: 1 }),
    ])
    expect(groups[0].items.map(i => i.entity_id)).toEqual(['near', 'far'])
  })

  it('returns no groups for an empty graph (so the empty state shows)', () => {
    expect(groupConnectedRecords([])).toEqual([])
  })

  it('never emits a group for an entity type the graph did not return', () => {
    const groups = groupConnectedRecords([rec({ entity_id: 'x', entity_type: 'deal' })])
    expect(groups.map(g => g.type)).toEqual(['deal'])
  })
})
