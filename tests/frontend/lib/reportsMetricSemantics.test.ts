import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = process.cwd()
const src = readFileSync(join(ROOT, 'src', 'pages', 'Reports.tsx'), 'utf-8')

/**
 * RPT-01/02/03/05 resolution lock.
 *
 * The Reports surface aggregates invoices, payments and tasks. Its open ledger
 * items were about MEANING, not plumbing: the numbers must not be presented as
 * something the data cannot support. The resolution chosen in the source is
 * honest labelling plus a real range check, and separate (not fractional)
 * task cohorts. This test locks that resolution so a later edit cannot quietly
 * reintroduce a claim the query cannot honour.
 */
describe('Reports metrics stay honestly labelled (RPT-01/02/03/05)', () => {
  it('RPT-05: rejects a reversed date range with a visible message', () => {
    expect(src).toMatch(/if\s*\(\s*from\s*>\s*to\s*\)/)
    expect(src).toMatch(/start date must be on or before the end date/i)
  })

  it('RPT-02: does not claim the outstanding total is a historical snapshot', () => {
    // The label must name the actual mechanism (current status + update time).
    expect(src).toMatch(/Outstanding invoices updated by period end \(current status\)/)
    expect(src).toMatch(/not a historical status snapshot/)
    // And it must not assert an as-of reconstruction it cannot compute.
    expect(src).not.toMatch(/Outstanding invoices at period end/i)
  })

  it('RPT-03: discloses that paid timing is a proxy, not a paid_at timestamp', () => {
    expect(src).toMatch(/updated_at as a proxy/i)
    expect(src).toMatch(/does not use a dedicated paid_at timestamp/i)
  })

  it('RPT-03: payment receipts come from payment records, not the invoice proxy', () => {
    expect(src).toMatch(/from payment records/i)
    expect(src).toMatch(/invoice_id/)
  })

  it('RPT-01: task cohorts are reported separately, never as one fraction', () => {
    expect(src).toMatch(/Tasks created in period/)
    expect(src).toMatch(/Tasks completed in period/)
    expect(src).toMatch(/separate period counts/i)
    // No "completed/total" ratio is rendered.
    expect(src).not.toMatch(/completedTasks\s*\/\s*stats\.totalTasks/)
    expect(src).not.toMatch(/totalTasks\s*\/\s*stats\.completedTasks/)
  })

  it('the surface fails closed rather than showing fabricated zeros', () => {
    // A query error must surface as "unavailable", never as a real zero.
    expect(src).toMatch(/Metrics are unavailable rather than zero/)
  })
})
