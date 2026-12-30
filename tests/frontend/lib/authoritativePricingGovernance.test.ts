import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('authoritative pricing governance contracts', () => {
  it('derives NGN catalogue values from USD cents using the approved FX policy', () => {
    const migration = read('supabase/migrations/20261230220000_authoritative_pricing_fx_governance.sql')
    expect(migration).toContain("policy_key, ngn_per_usd, effective_from, reason")
    expect(migration).toContain("'catalogue', 1500")
    expect(migration).toContain('v_usd_cents * v_rate')
    expect(migration).toContain('avenize_plan_price_minor_units')
    expect(migration).toContain("p_currency text")
  })

  it('routes both legacy checkout RPCs and public catalogue through one resolver', () => {
    const migration = read('supabase/migrations/20261230220000_authoritative_pricing_fx_governance.sql')
    expect(migration).toContain("avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'NGN')")
    expect(migration).toContain("avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'USD')")
    expect(migration).toContain("public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'NGN')")
  })

  it('keeps VAT outside base catalogue pricing and applies it consistently to Paystack plans', () => {
    const paystack = read('supabase/functions/paystack-plan-catalog-sync/index.ts')
    expect(paystack).toContain("p_currency:currency")
    expect(paystack).toContain("currency==='NGN'?Math.round(baseAmount*0.075):0")
    expect(paystack).toContain('const amount=baseAmount+taxAmount')
    const migration = read('supabase/migrations/20261230220000_authoritative_pricing_fx_governance.sql')
    expect(migration).toContain("'monthly_cents', public.avenize_plan_price_minor_units")
  })

  it('checks Paddle prices in the same USD-cent unit as the catalogue', () => {
    const paddle = read('supabase/functions/paddle-checkout/index.ts')
    expect(paddle).toContain("p_currency: 'USD'")
    expect(paddle).toContain('Math.round(providerAmount * 100)')
    expect(paddle).toContain('providerAmountCents !== catalogCents')
  })
})
