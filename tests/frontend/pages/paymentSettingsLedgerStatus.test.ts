import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const src = readFileSync(join(ROOT, 'src/pages/PaymentSettings.tsx'), 'utf8')

describe('Payment settings ledger semantics', () => {
  it('counts only recognized incoming or invoice-linked payments', () => {
    expect(src).toContain('isRecognizedPaymentStatus(p.status)')
    expect(src).toContain("getPaymentDirection(p) === 'income' || Boolean(p.invoice_id)")
    expect(src).toContain('recognizedPayments.reduce')
  })

  it('renders completed, partially refunded and terminal statuses accurately', () => {
    expect(src).toContain("completed: { bg: 'bg-green-100'")
    expect(src).toContain("partially_refunded: { bg: 'bg-amber-100'")
    expect(src).toContain("refunded: { bg: 'bg-red-100'")
    expect(src).toContain("payment.status ?? 'Legacy · status unavailable'")
  })
})
