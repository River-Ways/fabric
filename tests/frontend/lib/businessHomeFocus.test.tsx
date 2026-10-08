import { describe, expect, it, afterEach } from 'vitest'
import { render, screen, cleanup } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import BusinessCommandCenter from '../../../src/components/BusinessCommandCenter'
import { getFunctionHome } from '../../../src/lib/functionHome'
import type { BusinessHealth, Recommendation, ValueLedger } from '../../../src/lib/businessOS'

afterEach(cleanup)

const health = (score: number | null): BusinessHealth =>
  ({ overall_score: score, dimension_scores: {} } as unknown as BusinessHealth)

const rec = (over: Partial<Recommendation> = {}): Recommendation =>
  ({
    id: 'r1',
    statement: 'Chase the overdue receivable',
    severity: 'warning',
    expected_impact: { description: 'Recovers cash' },
    ...over,
  } as unknown as Recommendation)

function renderHome(over: {
  health?: BusinessHealth | null
  recommendations?: Recommendation[]
  ledger?: ValueLedger | null
  actions?: Array<{ id: string; title: string; to: string; tone: 'red' | 'amber' | 'blue'; detail?: string }>
  fn?: Parameters<typeof getFunctionHome>[0]
} = {}) {
  const fn = over.fn ?? 'general'
  const homeConfig = getFunctionHome(fn, 'executive')
  return render(
    <MemoryRouter>
      <BusinessCommandCenter
        brain={null}
        health={over.health === undefined ? health(88) : over.health}
        recommendations={over.recommendations ?? []}
        ledger={over.ledger ?? null}
        actions={over.actions ?? []}
        functionLabel="Business"
        seniorityLabel="Executive"
        homeConfig={homeConfig}
      />
    </MemoryRouter>,
  )
}

describe('homepage is a perspective, not a dashboard catalogue', () => {
  it('answers "where am I" in words, not only in colour', () => {
    renderHome({ health: health(88) })
    // A colour alone would be unreadable to a screen reader and ambiguous to a
    // non-technical owner, so the state must be stated as text.
    expect(screen.getByText('Your business is healthy.')).toBeTruthy()
  })

  it('states an at-risk business plainly', () => {
    renderHome({ health: health(30) })
    expect(screen.getByText('Your business is at risk.')).toBeTruthy()
  })

  it('explains the one thing that would produce a missing score', () => {
    renderHome({ health: health(null) })
    expect(screen.getByText('Your business is building the picture.')).toBeTruthy()
    expect(screen.getByText(/needs one metric with both a value and a target/i)).toBeTruthy()
  })

  it('leads with ONE dominant focus and a single primary action', () => {
    renderHome({
      actions: [
        { id: 'a1', title: 'Approve the expense claim', to: '/app/approvals', tone: 'red' },
        { id: 'a2', title: 'Review payroll', to: '/app/finance', tone: 'amber' },
      ],
    })
    // The most urgent item is the focus; it is the only element with the
    // primary CTA, so nothing competes for attention on first paint.
    expect(screen.getByText('Approve the expense claim')).toBeTruthy()
    expect(screen.getAllByRole('link', { name: /take action/i })).toHaveLength(1)
  })

  it('shows the healthy empty state rather than an empty catalogue', () => {
    renderHome({ recommendations: [], actions: [] })
    expect(screen.getByText('Nothing needs your attention right now.')).toBeTruthy()
    // No "What matters now" heading when there is genuinely nothing.
    expect(screen.queryByText('Also worth knowing')).toBeNull()
  })

  it('reveals supporting signals progressively instead of dumping them', () => {
    const actions = Array.from({ length: 6 }, (_, i) => ({
      id: `a${i}`,
      title: `Signal ${i + 1}`,
      to: '/app/tasks',
      tone: 'amber' as const,
    }))
    renderHome({ actions })
    // One focus + 3 visible supporting signals; the remaining 2 stay folded.
    expect(screen.getByText('Show 2 more')).toBeTruthy()
    // Folded content is inside a <details> the user must open — native
    // disclosure, so it stays keyboard- and screen-reader-accessible.
    const details = document.querySelectorAll('details')
    expect(details.length).toBeGreaterThan(0)
  })

  it('keeps deep detail behind a disclosure, not on first paint', () => {
    renderHome()
    const summary = screen.getByText('Explore your business')
    const details = summary.closest('details')
    expect(details).not.toBeNull()
    // Collapsed by default: the homepage is the front door, not the warehouse.
    expect((details as HTMLDetailsElement).open).toBe(false)
  })

  it('does not advertise recorded value when the ledger holds none', () => {
    renderHome({ ledger: { total_value: 0 } as unknown as ValueLedger })
    expect(screen.queryByText(/verified value for this business/i)).toBeNull()
  })

  it('states recorded value in plain language when it exists', () => {
    renderHome({ ledger: { total_value: 2_400_000 } as unknown as ValueLedger })
    expect(screen.getByText('₦2.4M')).toBeTruthy()
  })

  it('gives each function its own exploration destinations', () => {
    const finance = getFunctionHome('finance', 'executive')
    render(
      <MemoryRouter>
        <BusinessCommandCenter
          brain={null} health={health(80)} recommendations={[]} ledger={null} actions={[]}
          functionLabel="Finance" seniorityLabel="Executive" homeConfig={finance}
        />
      </MemoryRouter>,
    )
    // Finance's own declared signals, not a generic whole-business list.
    expect(screen.getByText('Receivables')).toBeTruthy()
    expect(screen.getByText('Profit')).toBeTruthy()
  })
})
