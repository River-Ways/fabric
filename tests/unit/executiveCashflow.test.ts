import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import {
  CASHFLOW_PAGE_SIZE,
  fetchPaginatedCashflowEntries,
  summarizeCashflow,
} from '../../src/lib/executiveCashflow'

describe('executive cashflow source', () => {
  it('uses the canonical tenant-scoped cashflow table in both finance views', () => {
    const cockpit = readFileSync(resolve(process.cwd(), 'src/pages/ExecutiveCockpit.tsx'), 'utf8')
    const cashFlowPage = readFileSync(resolve(process.cwd(), 'src/pages/CashFlow.tsx'), 'utf8')

    expect(cockpit).toContain("from('cashflow_entries')")
    expect(cockpit).toContain(".eq('business_id', bid)")
    expect(cockpit).not.toContain("from('transactions')")
    expect(cockpit).toContain("cashflow.status === 'unavailable' ? 'UNKNOWN'")
    expect(cockpit).toContain("claim: dealsAvailable ? 'FACT' : 'UNKNOWN'")
    expect(cockpit).toContain("claim: staffAvailable ? 'FACT' : 'UNKNOWN'")
    expect(cockpit).toContain("capacityAvailable ? 'INFERENCE' : 'UNKNOWN'")
    expect(cockpit).toContain('No active business workspace is available for this account.')
    expect(cashFlowPage).toContain("from('cashflow_entries')")
    expect(cashFlowPage).toContain(".eq('business_id', businessId)")
    expect(cashFlowPage).not.toContain("from('cashflow')")
    expect(cashFlowPage).toContain('No active business workspace is available for this account.')
    expect(cashFlowPage).toContain('Cash flow is unavailable')
  })

  it('summarizes income, expenses and month-by-month cash history', () => {
    const result = summarizeCashflow([
      { amount: 120000, type: 'income', date: '2026-11-03' },
      { amount: 25000, type: 'expense', date: '2026-11-14' },
      { amount: 50000, type: 'income', date: '2026-12-01' },
      { amount: 10000, type: 'expense', date: '2026-12-02' },
    ])

    expect(result).toMatchObject({
      status: 'available',
      totalIncome: 170000,
      totalExpenses: 35000,
      netCash: 135000,
      incomeHistory: [120000, 50000],
      expenseHistory: [25000, 10000],
      netHistory: [95000, 40000],
      entryCount: 4,
    })
  })

  it('normalizes database numeric strings before aggregating income and expenses', () => {
    const result = summarizeCashflow([
      { amount: '120000.50', type: 'income', date: '2026-11-03' },
      { amount: '25000.25', type: 'expense', date: '2026-11-14' },
      { amount: 500, type: 'income', date: '2026-11-15' },
    ])

    expect(result).toMatchObject({
      status: 'available',
      totalIncome: 120500.5,
      totalExpenses: 25000.25,
      netCash: 95475.25,
    })
  })

  it('distinguishes an empty ledger from an unavailable data source', () => {
    expect(summarizeCashflow([])).toMatchObject({
      status: 'empty',
      totalIncome: 0,
      totalExpenses: 0,
      netCash: 0,
      entryCount: 0,
    })
    expect(summarizeCashflow(null)).toMatchObject({
      status: 'unavailable',
      totalIncome: null,
      totalExpenses: null,
      netCash: null,
      entryCount: null,
    })
  })

  it('paginates in 500-row windows until the final short page', async () => {
    const calls: Array<[number, number]> = []
    const rows = Array.from({ length: CASHFLOW_PAGE_SIZE + 2 }, (_, i) => ({ id: String(i) }))
    const result = await fetchPaginatedCashflowEntries(async (from, to) => {
      calls.push([from, to])
      return { data: rows.slice(from, to + 1), error: null }
    })

    expect(calls).toEqual([[0, 499], [500, 999]])
    expect(result).toHaveLength(CASHFLOW_PAGE_SIZE + 2)
  })

  it('propagates query failures instead of presenting failed data as zero', async () => {
    await expect(fetchPaginatedCashflowEntries(async () => ({
      data: null,
      error: new Error('cashflow query failed'),
    }))).rejects.toThrow('cashflow query failed')
  })
})
