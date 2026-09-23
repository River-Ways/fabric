import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

/**
 * Commercial contract: the module gate must not refuse a capability the
 * customer was sold.
 *
 * A paid Starter business (₦15,000/mo, published "Core CRM & deals") was
 * denied the CRM module because `module_plan_tiers` and `pricing_tiers` were
 * authored independently. Free businesses received an empty navigation even
 * during the server-side 7-day trial. These tests lock the corrected ladder so
 * a future edit cannot silently re-break it.
 */

const ROOT = resolve(__dirname, '../../..')
const MIGRATIONS = resolve(ROOT, 'supabase/migrations')

const read = (p: string) => readFileSync(p, 'utf8')

/** The winning (chain-last) definition of a thing across all migrations. */
function winningMigration(pattern: RegExp): string {
  const { execSync } = require('node:child_process') as typeof import('node:child_process')
  const files = execSync(`ls ${MIGRATIONS}/*.sql | sort`).toString().trim().split('\n')
  let last: string | null = null
  for (const f of files) {
    if (pattern.test(read(f))) last = f
    pattern.lastIndex = 0
  }
  if (!last) throw new Error(`no migration matches ${pattern}`)
  return last
}

const ALIGNMENT = resolve(
  MIGRATIONS,
  '20260923120000_entitlement_alignment_module_tiers.sql',
)

describe('module tier ↔ pricing coherence (commercial contract)', () => {
  const sql = read(ALIGNMENT)

  it('is the authoritative module_plan_tiers seed', () => {
    expect(winningMigration(/INSERT INTO\s+(?:public\.)?module_plan_tiers/i)).toBe(ALIGNMENT)
  })

  it('is the authoritative resolve_plan_tier definition', () => {
    expect(winningMigration(/FUNCTION\s+(?:public\.)?resolve_plan_tier/i)).toBe(ALIGNMENT)
  })

  it('maps every published plan to a strictly increasing tier', () => {
    // price ladder order (ascending) -> tier, highest tier wins
    const tier = (plan: string) => {
      const m = sql.match(new RegExp(`WHEN '${plan}'\\s+THEN (\\d+)`, 'i'))
      return m ? Number(m[1]) : null
    }
    const ladder = ['starter', 'team', 'business', 'pro', 'scale']
    const tiers = ladder.map(tier)
    expect(tiers.every((t) => t !== null)).toBe(true)
    for (let i = 1; i < tiers.length; i++) {
      expect(tiers[i]!).toBeGreaterThan(tiers[i - 1]!)
    }
  })

  it('opens CRM at Starter, because Starter publishes "Core CRM & deals"', () => {
    const crmTier = sql.match(/\(\s*'crm'\s*,\s*(\d+)/)![1]
    const starterTier = sql.match(/WHEN 'starter'\s+THEN (\d+)/i)![1]
    expect(Number(crmTier)).toBeLessThanOrEqual(Number(starterTier))
  })

  it('opens Finance at Starter, because Starter publishes invoicing', () => {
    const finTier = sql.match(/\(\s*'finance'\s*,\s*(\d+)/)![1]
    const starterTier = sql.match(/WHEN 'starter'\s+THEN (\d+)/i)![1]
    expect(Number(finTier)).toBeLessThanOrEqual(Number(starterTier))
  })

  it('gives Free a genuinely usable product (not zero modules)', () => {
    const freeTier = sql.match(/WHEN 'free'\s+THEN (\d+)/i)![1]
    const atOrBelow = [...sql.matchAll(/\(\s*'([a-z_]+)'\s*,\s*(\d+)/g)].filter(
      (m) => Number(m[2]) <= Number(freeTier),
    )
    expect(atOrBelow.length).toBeGreaterThanOrEqual(4)
    for (const key of ['tasks', 'calendar', 'chat', 'knowledge']) {
      expect(atOrBelow.map((m) => m[1])).toContain(key)
    }
  })

  it('grants the trial the same product the feature gate grants', () => {
    // has_feature() returns true for every feature during an active trial, so
    // the tier resolver must also resolve to the top rung or the navigation
    // is empty while the gates say yes.
    expect(sql).toMatch(/trial_ends_at > now\(\)[\s\S]{0,80}RETURN 5/)
  })

  it('never lowers a module below what its tier note justifies', () => {
    // Guard the intent: advanced capabilities stay behind higher tiers.
    const tier = (k: string) => Number(sql.match(new RegExp(`\\(\\s*'${k}'\\s*,\\s*(\\d+)`))![1])
    expect(tier('sso')).toBeGreaterThanOrEqual(5)
    expect(tier('multi_company')).toBeGreaterThanOrEqual(5)
    expect(tier('cockpit')).toBeGreaterThanOrEqual(4)
  })

  it('client feature gate does not deny CRM at Starter either', () => {
    // The client's useEntitlement layer is a second authority. It unions the
    // server's entitlement features with its own table, so it cannot re-deny a
    // sold capability — but assert the PAID_FEATURES table still names crm so a
    // future edit cannot silently contradict the price ladder.
    // (Scoped to PAID_FEATURES: `PLANS` also has a `starter:` key, and matching
    // that one first is how this assertion was initially mis-written.)
    const client = read(resolve(ROOT, 'src/lib/useEntitlement.ts'))
    const table = client.match(/const PAID_FEATURES[\s\S]*?\n\}/)![0]
    const starter = table.match(/starter:\s*\{([^}]*)\}/)![1]
    expect(starter).toMatch(/crm:\s*true/)
    expect(starter).toMatch(/invoicing|support_tickets/)
  })

  it('client feature gate grants the whole product during the trial', () => {
    // Mirrors has_feature() and resolve_plan_tier(): an active trial must not
    // be denied by the client layer either.
    const client = read(resolve(ROOT, 'src/lib/useEntitlement.ts'))
    expect(client).toMatch(/trialIsActive\(entitlement\)\) return ALL_TRIAL_FEATURES/)
  })
})
