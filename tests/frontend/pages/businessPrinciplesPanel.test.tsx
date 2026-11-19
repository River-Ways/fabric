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

describe('BusinessPrinciplesPanel metric formatting', () => {
  it('formats canonical duration and numeric units for business owners', () => {
    render(
      <MemoryRouter>
        <BusinessPrinciplesPanel
          metrics={[
            metric({
              metric_key: 'avg_collection_period_days',
              name: 'Average collection period',
              unit: 'duration_days',
              current_value: 7.5,
            }),
            metric({
              metric_key: 'inventory_turnover_proxy',
              name: 'Inventory movement',
              unit: 'number',
              current_value: 1.25,
            }),
          ]}
          health={null}
        />
      </MemoryRouter>
    )

    expect(screen.getByText('7.5 days')).toBeTruthy()
    expect(screen.getByText('Payment-recording lag (proxy)')).toBeTruthy()
    expect(screen.getByText('1.25')).toBeTruthy()
  })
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
    expect(screen.getByText(/125/)).toBeTruthy()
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

describe('recurring revenue navigation', () => {
  it('opens the customer success lifecycle workspace', () => {
    const { container } = render(
      <MemoryRouter>
        <BusinessPrinciplesPanel metrics={[]} health={null} />
      </MemoryRouter>
    )

    expect(container.querySelector('[data-principle="recurring"] a')?.getAttribute('href')).toBe('/app/customer-success')
  })
})

describe('durable memory navigation', () => {
  it('describes available history without claiming a coverage metric', () => {
    render(
      <MemoryRouter>
        <BusinessPrinciplesPanel metrics={[]} health={null} />
      </MemoryRouter>
    )

    expect(screen.getByText(/Lessons, decisions, and event history are available/)).toBeTruthy()
    expect(screen.getByText(/Memory coverage and decision-outcome rates are not yet measured/)).toBeTruthy()
  })
})

describe('leverage navigation', () => {
  it('opens the automation reliability workspace', () => {
    const { container } = render(
      <MemoryRouter>
        <BusinessPrinciplesPanel metrics={[]} health={null} />
      </MemoryRouter>
    )

    expect(container.querySelector('[data-principle="leverage"] a')?.getAttribute('href')).toBe('/app/automations')
    expect(screen.getByText(/Automation reliability and recovery are available in Automations/)).toBeTruthy()
  })
})

describe('capital velocity metric caveats', () => {
  it('labels payment-recording lag and inventory movement as proxies', () => {
    render(
      <MemoryRouter>
        <BusinessPrinciplesPanel metrics={[]} health={null} />
      </MemoryRouter>
    )

    expect(screen.getByText(/Collection period is currently a payment-recording-lag proxy/)).toBeTruthy()
    expect(screen.getByText(/Inventory movement counts distinct products sold, not turnover/)).toBeTruthy()
  })
})
