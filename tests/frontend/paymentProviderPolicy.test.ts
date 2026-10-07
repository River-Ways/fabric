import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

describe('payment provider policy', () => {
  it('routes NGN through Paystack and USD through Paddle', () => {
    const source = readFileSync(resolve(process.cwd(), 'src/lib/payments.ts'), 'utf8')
    expect(source).toContain("checkoutProviderForCurrency")
    expect(source).toContain("currency === 'USD' ? 'paddle' : 'paystack'")
    expect(source).toContain("'subscription-management'")
    expect(source).toContain("'paddle-checkout'")
  })
})
