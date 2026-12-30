import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('authoritative pricing and FX governance', () => {
  const migration = read('supabase/migrations/20261230220000_authoritative_pricing_fx_governance.sql')
  const paddle = read('supabase/functions/paddle-checkout/index.ts')
  const paystackSync = read('supabase/functions/paystack-plan-catalog-sync/index.ts')
  const checkout = read('supabase/functions/subscription-management/index.ts')

  it('uses USD minor units as the source and derives NGN at the approved 1,500 rate', () => {
    expect(migration).toContain("VALUES\n  (true, 1500")
    expect(migration).toContain("round(v_usd_price::numeric * v_rate)::bigint")
    expect(migration).toContain('avenize_plan_price_minor_units')
    expect(migration).toContain('pricing_fx_policy_events')
  })

  it('removes the stale hard-coded NGN fallback and keeps both currency RPCs aligned', () => {
    expect(migration).toContain("public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'NGN')")
    expect(migration).toContain("public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'USD')")
    expect(migration).not.toContain("when 'starter' then case when p_billing_cycle")
  })

  it('routes Paystack checkout and provider-plan sync through canonical pricing', () => {
    expect(checkout).toContain("admin.rpc(currency==='USD'?'plan_price_usd_cents':'plan_price_cents'")
    expect(paystackSync).toContain("admin.rpc('get_pricing_tiers')")
    expect(paystackSync).toContain('tier.monthly_cents')
    expect(paystackSync).not.toContain('founding_monthly_cents')
  })

  it('routes Paddle checkout through the same effective USD price RPC', () => {
    expect(paddle).toContain("admin.rpc('plan_price_usd_cents'")
    expect(paddle).not.toContain('usd_founding_monthly_cents')
    expect(paddle).not.toContain('usd_future_monthly_cents')
  })

  it('keeps tax separate from catalogue prices and does not rewrite subscription snapshots', () => {
    expect(migration).not.toMatch(/UPDATE\s+public\.business_subscriptions/i)
    expect(migration).not.toMatch(/UPDATE\s+public\.payment_transactions/i)
    expect(checkout).toContain("currency==='NGN'?Math.round(baseAmountCents*0.075):0")
  })
})
