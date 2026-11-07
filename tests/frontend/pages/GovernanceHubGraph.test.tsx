import { beforeEach, describe, expect, it, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { GraphTab } from '../../../src/pages/GovernanceHub'
import { fetchGraphOverview } from '../../../src/lib/businessOS'

vi.mock('../../../src/lib/businessOS', () => ({
  fetchGraphOverview: vi.fn(),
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
