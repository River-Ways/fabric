import { beforeEach, describe, expect, it, vi } from 'vitest'
import { fireEvent, render, screen, waitFor } from '@testing-library/react'
import { BusinessMemoryPanel } from '../../../src/components/BusinessMemoryPanel'
import {
  deleteBusinessMemoryNote,
  indexBusinessMemoryNote,
  searchBusinessMemory,
} from '../../../src/lib/businessMemory'

vi.mock('../../../src/lib/businessMemory', () => ({
  deleteBusinessMemoryNote: vi.fn(),
  indexBusinessMemoryNote: vi.fn(),
  searchBusinessMemory: vi.fn(),
}))

describe('BusinessMemoryPanel', () => {
  beforeEach(() => vi.clearAllMocks())

  it('keeps the memory editor collapsed until requested', () => {
    render(<BusinessMemoryPanel />)
    expect(screen.queryByLabelText('Business memory note title')).toBeNull()
    fireEvent.click(screen.getByRole('button', { name: /business memory/i }))
    expect(screen.getByLabelText('Business memory note title')).toBeTruthy()
    expect(screen.getByLabelText('Search business memory')).toBeTruthy()
  })

  it('validates a note before submitting and confirms successful indexing', async () => {
    vi.mocked(indexBusinessMemoryNote).mockResolvedValue({
      success: true,
      item: {
        id: 'note-row',
        source_type: 'manual_note',
        source_id: 'a2b1c3d4-e5f6-4789-8123-123456789abc',
        title: 'Quarterly decision',
        updated_at: '2026-11-07T00:00:00.000Z',
      },
    })
    render(<BusinessMemoryPanel />)
    fireEvent.click(screen.getByRole('button', { name: /business memory/i }))
    fireEvent.change(screen.getByLabelText('Business memory note title'), { target: { value: 'Quarterly decision' } })
    fireEvent.change(screen.getByLabelText('Business memory note content'), { target: { value: 'We will focus on renewals before expanding acquisition spend.' } })
    fireEvent.click(screen.getByRole('button', { name: /save note/i }))
    await waitFor(() => expect(indexBusinessMemoryNote).toHaveBeenCalledTimes(1))
    expect(screen.getByRole('status').textContent).toContain('Saved to your business memory')
  })

  it('labels the no-secret full-text fallback as text relevance', async () => {
    vi.mocked(searchBusinessMemory).mockResolvedValue({
      success: true,
      search_mode: 'text',
      results: [{
        chunk_id: 'chunk-text',
        source_type: 'manual_note',
        source_id: 'a2b1c3d4-e5f6-4789-8123-123456789abc',
        chunk_index: 0,
        title: 'Renewal terms',
        content: 'Renewals are prioritised before acquisition expansion.',
        metadata: {},
        similarity: 0.55,
      }],
    })
    render(<BusinessMemoryPanel />)
    fireEvent.click(screen.getByRole('button', { name: /business memory/i }))
    fireEvent.change(screen.getByLabelText('Search business memory'), { target: { value: 'renewal terms' } })
    fireEvent.click(screen.getByRole('button', { name: /^search$/i }))
    expect(await screen.findByText('55% text relevance')).toBeTruthy()
  })

  it('labels semantic and text results separately when retrieval is mixed', async () => {
    vi.mocked(searchBusinessMemory).mockResolvedValue({
      success: true,
      search_mode: 'mixed',
      results: [{
        chunk_id: 'chunk-semantic',
        source_type: 'manual_note',
        source_id: 'a2b1c3d4-e5f6-4789-8123-123456789abc',
        chunk_index: 0,
        title: 'Expansion strategy',
        content: 'Semantic result content.',
        metadata: {},
        similarity: 0.82,
        match_mode: 'semantic',
      }, {
        chunk_id: 'chunk-text',
        source_type: 'manual_note',
        source_id: 'b2b1c3d4-e5f6-4789-8123-123456789abc',
        chunk_index: 0,
        title: 'Renewal terms',
        content: 'Text result content.',
        metadata: {},
        similarity: 0.55,
        match_mode: 'text',
      }],
    })
    render(<BusinessMemoryPanel />)
    fireEvent.click(screen.getByRole('button', { name: /business memory/i }))
    fireEvent.change(screen.getByLabelText('Search business memory'), { target: { value: 'growth and renewal' } })
    fireEvent.click(screen.getByRole('button', { name: /^search$/i }))
    expect(await screen.findByText('82% semantic match')).toBeTruthy()
    expect(screen.getByText('55% text relevance')).toBeTruthy()
  })

  it('renders search results and permits creator-note deletion', async () => {
    vi.mocked(searchBusinessMemory).mockResolvedValue({
      success: true,
      results: [{
        chunk_id: 'chunk-1',
        source_type: 'manual_note',
        source_id: 'a2b1c3d4-e5f6-4789-8123-123456789abc',
        chunk_index: 0,
        title: 'Renewal strategy',
        content: 'Prioritise renewals before increasing acquisition spend.',
        metadata: {},
        similarity: 0.82,
      }],
    })
    vi.mocked(deleteBusinessMemoryNote).mockResolvedValue({ success: true, deleted: true })
    render(<BusinessMemoryPanel />)
    fireEvent.click(screen.getByRole('button', { name: /business memory/i }))
    fireEvent.change(screen.getByLabelText('Search business memory'), { target: { value: 'renewal strategy' } })
    fireEvent.click(screen.getByRole('button', { name: /^search$/i }))
    await screen.findByText('Renewal strategy')
    expect(screen.getByText('82% semantic match')).toBeTruthy()
    fireEvent.click(screen.getByRole('button', { name: /remove renewal strategy/i }))
    await waitFor(() => expect(deleteBusinessMemoryNote).toHaveBeenCalledWith('a2b1c3d4-e5f6-4789-8123-123456789abc'))
    expect(screen.queryByText('Renewal strategy')).toBeNull()
  })
})
