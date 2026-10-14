import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const read = (rel: string) => readFileSync(join(ROOT, rel), 'utf8')

describe('Reports period metrics are labelled honestly', () => {
  const src = read('src/pages/Reports.tsx')

  it('shows completed tasks as a separate period count, not a mismatched ratio', () => {
    expect(src).toMatch(/label:'Tasks completed in period',value:String\(stats\.completedTasks\)/)
    expect(src).not.toContain('${stats.completedTasks}/${stats.totalTasks}')
  })

  it('does not hide completions for tasks created before the selected period', () => {
    expect(src).toMatch(/stats\.totalTasks===0&&stats\.completedTasks===0&&stats\.dealsWon===0/)
  })

  it('rejects a reversed date range before issuing report queries', () => {
    const guard = src.indexOf('if(from>to)')
    const queries = src.indexOf("supabase.from('deals')")
    expect(guard).toBeGreaterThan(-1)
    expect(queries).toBeGreaterThan(guard)
    expect(src.slice(guard, queries)).toContain('start date must be on or before the end date')
  })

  it('does not claim the current invoice status is a historical snapshot', () => {
    expect(src).toContain('Outstanding invoices updated by period end (current status)')
    expect(src).toContain('not a historical status snapshot')
    expect(src).not.toContain("label:'Outstanding invoices at period end'")
  })

  it('reports payments received from the canonical payments ledger, not invoice updated_at', () => {
    // RPT-03: a real payment-date source exists (payments.date). The period
    // figure must come from invoice-linked payment records, not from the
    // invoice's last-update timestamp (which unrelated edits can move).
    expect(src).toContain("supabase.from('payments').select('amount')")
    expect(src).toMatch(/from\('payments'\)[\s\S]*?\.gte\('date',from\)\.lte\('date',to\)/)
    expect(src).toContain("label:'Payments received in period (from payment records)'")
    expect(src).toContain('Payments received sums invoice-linked payment records')
    expect(src).toContain('refunds are not netted out')
  })
})
