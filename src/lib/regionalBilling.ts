import { calculateTaxFromPolicy, resolveTaxPolicy } from './taxJurisdiction'

export type InvoiceLine = {
  description: string
  quantity: number
  unitAmountMinor: number
  taxRate?: number | null
}

export type RegionalInvoice = {
  invoiceId: string
  organizationId: string
  subsidiaryId: string
  customerCountryCode: string
  currency: string
  taxIncluded: boolean
  lines: InvoiceLine[]
}

export type InvoiceTotals = {
  subtotalMinor: number
  taxMinor: number
  totalMinor: number
}

export function calculateRegionalInvoiceTotals(invoice: RegionalInvoice): InvoiceTotals {
  const subtotalMinor = invoice.lines.reduce((sum, line) => sum + line.quantity * line.unitAmountMinor, 0)
  if (invoice.taxIncluded) return { subtotalMinor, taxMinor: 0, totalMinor: subtotalMinor }

  const policy = resolveTaxPolicy(invoice.customerCountryCode)
  const taxMinor = invoice.lines.reduce((sum, line) => {
    const rate = line.taxRate
    if (rate !== undefined && rate !== null) return sum + Math.round(line.quantity * line.unitAmountMinor * (rate / 100))
    const calculated = calculateTaxFromPolicy(line.quantity * line.unitAmountMinor, policy)
    if (calculated === null) throw new Error(`Tax calculation requires a billing provider for ${policy.countryCode}`)
    return sum + calculated
  }, 0)

  return {
    subtotalMinor,
    taxMinor,
    totalMinor: subtotalMinor + taxMinor,
  }
}

export function assertInvoiceCurrency(invoice: RegionalInvoice, expectedCurrency: string) {
  if (invoice.currency !== expectedCurrency) {
    throw new Error(`Invoice currency ${invoice.currency} does not match expected regional currency ${expectedCurrency}`)
  }
}
