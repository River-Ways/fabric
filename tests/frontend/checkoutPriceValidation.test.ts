import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

/**
 * The checkout edge function must never trust a browser-supplied price and must
 * fail closed on an unknown plan or an unusable price. These assertions run
 * against the real source so the contract cannot silently regress.
 */
describe('checkout price validation fails closed', () => {
  const source = readFileSync(
    resolve(process.cwd(), 'supabase/functions/subscription-management/index.ts'),
    'utf8',
  )

  it('rejects a plan code outside the canonical set before pricing', () => {
    expect(source).toMatch(/VALID_PLANS\s*=\s*\[[^\]]*'starter'[^\]]*'scale'[^\]]*\]/)
    expect(source).toContain("!VALID_PLANS.includes(body.planCode)")
  })

  it('derives the amount from the database, never from the request body', () => {
    expect(source).toContain("admin.rpc(currency==='USD'?'plan_price_usd_cents':'plan_price_cents'")
    // The request body must not carry a price field at all.
    expect(source).toMatch(/allowedFields[\s\S]*createCheckout[\s\S]*\['action','nativeApp','planCode','billingCycle','currency','attribution'\]/)
  })

  it('rejects a non-finite or non-positive price', () => {
    expect(source).toContain('Number.isFinite(baseAmountCents)')
    expect(source).toContain('baseAmountCents<=0')
  })
})
