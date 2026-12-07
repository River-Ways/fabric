export const CASHFLOW_PAGE_SIZE = 500

export type CashflowEntry = {
  id?: string
  amount: number | string | null
  type: string
  date: string | null
}

export type CashflowSummary = {
  status: 'available' | 'empty' | 'unavailable'
  totalIncome: number | null
  totalExpenses: number | null
  netCash: number | null
  incomeHistory: number[]
  expenseHistory: number[]
  netHistory: number[]
  entryCount: number | null
}

type CashflowPage<T> = {
  data: T[] | null
  error: unknown | null
}

export async function fetchPaginatedCashflowEntries<T>(
  fetchPage: (from: number, to: number) => Promise<CashflowPage<T>>,
  pageSize = CASHFLOW_PAGE_SIZE,
): Promise<T[]> {
  if (!Number.isInteger(pageSize) || pageSize < 1) {
    throw new RangeError('Cashflow page size must be a positive integer.')
  }

  const entries: T[] = []
  for (let from = 0; ; from += pageSize) {
    const { data, error } = await fetchPage(from, from + pageSize - 1)
    if (error) throw error

    const page = data ?? []
    entries.push(...page)
    if (page.length < pageSize) return entries
  }
}

export function summarizeCashflow(entries: readonly CashflowEntry[] | null | undefined): CashflowSummary {
  if (entries == null) {
    return {
      status: 'unavailable',
      totalIncome: null,
      totalExpenses: null,
      netCash: null,
      incomeHistory: [],
      expenseHistory: [],
      netHistory: [],
      entryCount: null,
    }
  }

  const monthlyTotals: Record<string, { income: number; expense: number }> = {}
  let totalIncome = 0
  let totalExpenses = 0

  for (const entry of entries) {
    if (entry.amount == null) continue
    const amount = Number(entry.amount)
    if (!Number.isFinite(amount) || amount < 0) continue

    if (entry.type === 'income') totalIncome += amount
    else if (entry.type === 'expense') totalExpenses += amount
    else continue

    const month = entry.date?.slice(0, 7)
    if (!month || !/^\d{4}-\d{2}$/.test(month)) continue
    if (!monthlyTotals[month]) monthlyTotals[month] = { income: 0, expense: 0 }
    if (entry.type === 'income') monthlyTotals[month].income += amount
    if (entry.type === 'expense') monthlyTotals[month].expense += amount
  }

  const months = Object.keys(monthlyTotals).sort()
  const incomeHistory = months.map(month => monthlyTotals[month].income)
  const expenseHistory = months.map(month => monthlyTotals[month].expense)

  return {
    status: entries.length === 0 ? 'empty' : 'available',
    totalIncome,
    totalExpenses,
    netCash: totalIncome - totalExpenses,
    incomeHistory,
    expenseHistory,
    netHistory: months.map(month => monthlyTotals[month].income - monthlyTotals[month].expense),
    entryCount: entries.length,
  }
}
