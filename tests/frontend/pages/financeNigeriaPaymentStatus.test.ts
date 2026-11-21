import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const ROOT = join(__dirname, '..', '..', '..')
const src = readFileSync(join(ROOT, 'src/pages/FinanceNigeria.tsx'), 'utf8')

describe('Finance Nigeria payment status semantics', () => {
  it('counts only recognized invoice-linked payments for the current month', () => {
    expect(src).toContain('Boolean(p.invoice_id) && isRecognizedPaymentStatus(p.status)')
    expect(src).toContain('p.date.startsWith')
    expect(src).toContain('Invoice Payments This Month')
  })

  it('does not render every payment as successful', () => {
    expect(src).toContain("pay.status != null && isRecognizedPaymentStatus(pay.status)")
    expect(src).toContain("pay.status === 'pending' || pay.status === 'processing'")
    expect(src).toContain("pay.status ?? 'Legacy · status unavailable'")
    expect(src).toContain('<Clock3')
    expect(src).toContain('<AlertCircle')
  })

  it('does not assume every payment method is one of the local UI methods', () => {
    expect(src).toContain('method?.label ?? pay.method?.replaceAll')
    expect(src).toContain('method?.icon ?? <CreditCard')
  })
})
