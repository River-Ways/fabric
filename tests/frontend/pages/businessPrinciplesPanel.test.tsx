import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { describe, expect, it } from 'vitest'
import { BusinessPrinciplesPanel } from '../../../src/components/BusinessPrinciplesPanel'
import type { GovernedMetric } from '../../../src/lib/businessOS'

const metric = (overrides: Partial<GovernedMetric>): GovernedMetric => ({
  metric_key: 'receivables_outstanding',
  name: 'Receivables outstanding',
  category: 'Finance',
  unit: 'currency',
  formula: 'Canonical invoice balances',
  current_value: 125000,
  previous_value: 100000,
  change_percent: 25,
  sample_size: 8,
  confidence: 'high',
  insufficient_note: null,
  period: 'month',
  last_calculated_at: '2026-11-19T10:00:00Z',
  ...overrides,
})

describe('BusinessPrinciplesPanel', () => {
  it('renders all five principles and does not invent recurring-revenue values', () => {
    const { container } = render(
      <MemoryRouter>
        <BusinessPrinciplesPanel metrics={[metric({})]} health={null} />
      </MemoryRouter>
    )

    for (const key of ['leverage', 'capital', 'durability', 'simplicity', 'recurring']) {
      expect(container.querySelector(`[data-principle="${key}"]`)).not.toBeNull()
    }
    expect(screen.getByText(/Recurring customer revenue is not yet measured/)).toBeTruthy()
    expect(screen.queryByText('₦125,000')).toBeNull()
  })

  it('shows only metrics returned by the governed registry', () => {
    render(
      <MemoryRouter>
        <BusinessPrinciplesPanel
          metrics={[metric({ current_value: 125000 })]}
          health={null}
        />
      </MemoryRouter>
    )

    expect(screen.getByText('Receivables outstanding')).toBeTruthy()
    expect(screen.getByText('125K')).toBeTruthy()
    expect(screen.getByText('High confidence')).toBeTruthy()
  })

  it('uses the insufficient-data explanation instead of displaying a misleading number', () => {
    render(
      <MemoryRouter>
        <BusinessPrinciplesPanel
          metrics={[metric({
            current_value: null,
            confidence: 'insufficient',
            insufficient_note: 'Not enough completed periods',
          })]}
          health={null}
        />
      </MemoryRouter>
    )

    expect(screen.getByText('Not enough completed periods')).toBeTruthy()
    expect(screen.queryByText('125K')).toBeNull()
  })
})
