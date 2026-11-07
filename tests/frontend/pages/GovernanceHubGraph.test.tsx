import { beforeEach, describe, expect, it, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { GraphTab } from '../../../src/pages/GovernanceHub'
import { businessSearch, fetchConnectedRelationships, fetchGraphOverview } from '../../../src/lib/businessOS'

vi.mock('../../../src/lib/businessOS', () => ({
  businessSearch: vi.fn(),
  fetchGraphOverview: vi.fn(),
  fetchConnectedRelationships: vi.fn(),
}))

describe('GovernanceHub Business Graph tab', () => {
  beforeEach(() => vi.clearAllMocks())

  it('shows tenant graph counts and relationship summaries', async () => {
    vi.mocked(fetchGraphOverview).mockResolvedValue({
      authorized: true,
      total_edges: 7,
      nodes_by_type: [
        { entity_type: 'deal', node_count: 3 },
        { entity_type: 'invoice', node_count: 4 },
      ],
      edges_by_relationship: [
        { relationship: 'created_invoice', edge_count: 4 },
        { relationship: 'for_customer', edge_count: 3 },
      ],
      hub_entities: [
        { entity_type: 'deal', entity_id: 'internal-id', connections: 4 },
      ],
    })
    render(<GraphTab bid="tenant-a" />)
    expect(await screen.findByText('Relationship edges')).toBeTruthy()
    expect(screen.getByText('7')).toBeTruthy()
    expect(screen.getByText('Connected entity types')).toBeTruthy()
    expect(screen.getByText('created invoice')).toBeTruthy()
    expect(screen.getByText(/4 connections/)).toBeTruthy()
    expect(fetchGraphOverview).toHaveBeenCalledWith('tenant-a')
    expect(screen.queryByText('internal-id')).toBeNull()
  })

  it('searches an entity and traverses its tenant-scoped relationships without exposing IDs', async () => {
    vi.mocked(fetchGraphOverview).mockResolvedValue({
      authorized: true,
      total_edges: 1,
      nodes_by_type: [],
      edges_by_relationship: [],
      hub_entities: [],
    })
    vi.mocked(businessSearch).mockResolvedValue({
      authorized: true,
      results: [{
        type: 'contact',
        id: '11111111-1111-4111-8111-111111111111',
        title: 'Northwind Supplies',
        subtitle: 'Customer',
        detail: null,
        route: '/app/contacts',
        created_at: '2026-11-07T00:00:00.000Z',
        rank: 1,
      }],
      counts: { contact: 1 },
      total: 1,
      query: 'Northwind',
    })
    vi.mocked(fetchConnectedRelationships).mockResolvedValue([{
      entity_type: 'customer',
      entity_id: '11111111-1111-4111-8111-111111111111',
      depth: 0,
      path: ['customer:11111111-1111-4111-8111-111111111111'],
    }, {
      entity_type: 'staff',
      entity_id: '22222222-2222-4222-8222-222222222222',
      depth: 1,
      path: ['customer:11111111-1111-4111-8111-111111111111', 'assigned_to', 'staff:22222222-2222-4222-8222-222222222222'],
    }])
    render(<GraphTab bid="tenant-a" />)
    fireEvent.change(await screen.findByLabelText('Search graph entities'), { target: { value: 'Northwind' } })
    fireEvent.click(screen.getByRole('button', { name: /^search$/i }))
    fireEvent.click(await screen.findByRole('button', { name: /Northwind Supplies/ }))
    expect(await screen.findByText('assigned to')).toBeTruthy()
    expect(fetchConnectedRelationships).toHaveBeenCalledWith('tenant-a', 'customer', '11111111-1111-4111-8111-111111111111', 3)
    expect(screen.queryByText('22222222-2222-4222-8222-222222222222')).toBeNull()
  })

  it('does not display graph data when access is denied', async () => {
    vi.mocked(fetchGraphOverview).mockResolvedValue({
      authorized: false,
      total_edges: 0,
      nodes_by_type: [],
      edges_by_relationship: [],
      hub_entities: [],
    })
    render(<GraphTab bid="tenant-b" />)
    expect(await screen.findByText('You do not have access to this business graph.')).toBeTruthy()
    expect(screen.queryByText('One connected business')).toBeNull()
  })

  it('shows a safe unavailable state when the graph RPC is missing', async () => {
    vi.mocked(fetchGraphOverview).mockResolvedValue(null)
    render(<GraphTab bid="tenant-a" />)
    expect(await screen.findByText('The business graph is not available in this database environment yet.')).toBeTruthy()
  })
})
