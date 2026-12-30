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

  it('routes Paddle USD checkout through the canonical USD resolver', () => {
    const paddle = readFileSync(
      resolve(process.cwd(), 'supabase/functions/paddle-checkout/index.ts'),
      'utf8',
    )
    expect(paddle).toContain("admin.rpc('plan_price_usd_cents'")
    expect(paddle).not.toContain('usd_founding_monthly_cents')
    expect(paddle).not.toContain('usd_future_monthly_cents')
  })

  it('builds Paystack provider plans from canonical current prices', () => {
    const sync = readFileSync(
      resolve(process.cwd(), 'supabase/functions/paystack-plan-catalog-sync/index.ts'),
      'utf8',
    )
    expect(sync).toContain("admin.rpc(currency==='USD'?'plan_price_usd_cents':'plan_price_cents'")
    expect(sync).not.toContain('function amountFor(')
    expect(sync).not.toContain('founding_monthly_cents')
  })

  it('keeps the USD resolver aligned with founding and future catalogue prices', () => {
    const migration = readFileSync(
      resolve(process.cwd(), 'supabase/migrations/20261230130000_pricing_change_approval_workflow.sql'),
      'utf8',
    )
    expect(migration).toContain('usd_founding_monthly_cents')
    expect(migration).toContain('usd_future_monthly_cents')
    expect(migration).toContain('public.plan_price_usd_cents')
  })

  it('removes direct API-role write privileges from the public pricing catalogue', () => {
    const migration = readFileSync(
      resolve(process.cwd(), 'supabase/migrations/20261230130000_pricing_change_approval_workflow.sql'),
      'utf8',
    )
    expect(migration).toContain('REVOKE INSERT, UPDATE, DELETE, TRUNCATE')
    expect(migration).toContain('FROM PUBLIC, anon, authenticated')
  })

  it('uses the existing zero-argument River Ways admin guard in every governance RPC', () => {
    const migration = readFileSync(
      resolve(process.cwd(), 'supabase/migrations/20261230130000_pricing_change_approval_workflow.sql'),
      'utf8',
    )
    expect(migration.split('public.is_riverways_admin()').length - 1).toBe(3)
    expect(migration).not.toContain('public.is_riverways_admin(v_actor)')
    expect(migration).not.toContain('public.is_riverways_admin(auth.uid())')
  })

  it('locks the catalogue before the proposal row to keep a consistent lock order', () => {
    const migration = readFileSync(
      resolve(process.cwd(), 'supabase/migrations/20261230130000_pricing_change_approval_workflow.sql'),
      'utf8',
    )
    const decision = migration.slice(migration.indexOf('CREATE OR REPLACE FUNCTION public.decide_pricing_change'))
    const catalogueLock = decision.indexOf('FROM public.pricing_tiers t')
    const proposalRowLock = decision.indexOf('WHERE id = p_proposal_id\n  FOR UPDATE')
    expect(catalogueLock).toBeGreaterThanOrEqual(0)
    expect(proposalRowLock).toBeGreaterThan(catalogueLock)
    expect(decision).toContain('FOR UPDATE')
  })
})
