import { render, screen } from '@testing-library/react'
import { describe, expect, it } from 'vitest'
import { AutomationReliabilityPanel, type AutomationReliability } from '../../../src/components/AutomationReliabilityPanel'

const health: AutomationReliability = {
  authorized: true,
  summary: {
    total_failed: 4,
    total_retried: 2,
    dead_lettered_count: 1,
    avg_retries_to_success: 1.5,
  },
  dead_lettered: [{
    id: 'run-1',
    automation_name: 'Notify overdue invoice',
    error_message: 'Notification provider unavailable',
    retry_count: 3,
    executed_at: '2026-11-19T09:00:00.000Z',
    last_attempted_at: '2026-11-19T09:08:00.000Z',
  }],
}

describe('AutomationReliabilityPanel', () => {
  it('shows retry outcomes and dead-lettered work for operator review', () => {
    render(<AutomationReliabilityPanel health={health} />)

    expect(screen.getByText('Automation reliability')).toBeTruthy()
    expect(screen.getByText(/All recorded runs · operational reliability, not a productivity measure/)).toBeTruthy()
    expect(screen.getByText('4')).toBeTruthy()
    expect(screen.getByText('2')).toBeTruthy()
    expect(screen.getByText('1')).toBeTruthy()
    expect(screen.getByText('Notify overdue invoice')).toBeTruthy()
    expect(screen.getByText('Notification provider unavailable')).toBeTruthy()
    expect(screen.getByText('Requires manual review')).toBeTruthy()
  })

  it('reports a clean queue when there are no dead letters', () => {
    render(<AutomationReliabilityPanel health={{
      ...health,
      summary: { ...health.summary!, dead_lettered_count: 0 },
      dead_lettered: [],
    }} />)

    expect(screen.getByText('No dead letters')).toBeTruthy()
    expect(screen.getByText('No dead-lettered automation runs need review.')).toBeTruthy()
  })

  it('does not expose data when the health RPC is unavailable or unauthorized', () => {
    const { rerender } = render(<AutomationReliabilityPanel health={null} unavailable />)
    expect(screen.getByText('Reliability details are unavailable. Check the automation health service.')).toBeTruthy()

    rerender(<AutomationReliabilityPanel health={{ authorized: false }} />)
    expect(screen.getByText('Your current role cannot access automation reliability for this business.')).toBeTruthy()
  })
})
