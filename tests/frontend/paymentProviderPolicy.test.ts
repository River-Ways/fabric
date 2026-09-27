import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

describe('payment provider policy', () => {
  it('routes NGN and USD checkout through the Paystack subscription function', () => {
    const source = readFileSync(resolve(process.cwd(), 'src/lib/payments.ts'), 'utf8')
    expect(source).toContain("'subscription-management'")
    expect(source).toContain("provider: 'paystack'")
    expect(source).not.toContain("'paddle-checkout'")
  })
})
