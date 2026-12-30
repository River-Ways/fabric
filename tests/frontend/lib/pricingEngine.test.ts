import { describe, it, expect } from 'vitest'

// Mirrors the canonical USD-first catalogue resolver and effective-price logic.
// NGN fixture amounts are USD cents × the approved 1,500 NGN/USD rate.
//   - getActiveTierPrice: returns the FOUNDING price while the founding period
//     is ongoing (founding_period_ends_at IS NULL or in the future). Returns
//     the FUTURE price once founding_period_ends_at has passed AND future_*
//     is set. priceLocked = true while founding is active (the subscriber keeps
//     their signup price on renewal).
//   - A 30-50% price increase is a CONFIG change (UPDATE pricing_tiers — set
//     founding_period_ends_at), NOT a code change. The edge function reads the
//     active price from the DB at checkout time.

type TierRow = {
  founding_monthly_cents: number
  founding_yearly_cents: number
  future_monthly_cents: number | null
  future_yearly_cents: number | null
  founding_period_ends_at: string | null
}

function activeMonthlyCents(t: TierRow, now: Date = new Date('2026-08-18')): number {
  const foundingEnded = t.founding_period_ends_at
    && new Date(t.founding_period_ends_at) < now
    && t.future_monthly_cents != null
  return foundingEnded ? t.future_monthly_cents! : t.founding_monthly_cents
}

function isPriceLocked(t: TierRow, now: Date = new Date('2026-08-18')): boolean {
  const foundingEnded = t.founding_period_ends_at
    && new Date(t.founding_period_ends_at) < now
    && t.future_monthly_cents != null
  return !foundingEnded
}

const STARTER: TierRow = {
  founding_monthly_cents: 2850000,
  founding_yearly_cents: 28500000,
  future_monthly_cents: 4050000,   // 40% increase, configured but not active
  future_yearly_cents: 40500000,
  founding_period_ends_at: null,    // founding period ongoing
}

describe('pricing engine — P0 #14 founding pricing + price-lock + future increase', () => {
  it('returns the founding price while the founding period is ongoing', () => {
    expect(activeMonthlyCents(STARTER)).toBe(2850000) // NGN derived from $19
  })

  it('returns the future price once the founding period ends (config-driven increase)', () => {
    const ended: TierRow = { ...STARTER, founding_period_ends_at: '2026-06-01' }
    // Now is 2026-08-18, founding ended 2026-06-01 -> future price active.
    expect(activeMonthlyCents(ended)).toBe(4050000)
  })

  it('keeps the founding price if founding_period_ends_at passed but future price is unset', () => {
    // Defensive: a premature founding_period_ends_at with no future price
    // should NOT jump to NULL/0 — it keeps the founding price (safe default).
    const noFuture: TierRow = { ...STARTER, founding_period_ends_at: '2026-06-01', future_monthly_cents: null }
    expect(activeMonthlyCents(noFuture)).toBe(2850000)
  })

  it('priceLocked is true during the founding period (the price-lock guarantee)', () => {
    expect(isPriceLocked(STARTER)).toBe(true)
  })

  it('priceLocked is false for new subscribers after the founding period ends', () => {
    const ended: TierRow = { ...STARTER, founding_period_ends_at: '2026-06-01' }
    expect(isPriceLocked(ended)).toBe(false)
  })

  it('a 30-50% increase is ~40% for the seeded tiers (within the directive range)', () => {
    const tiers: TierRow[] = [
      { founding_monthly_cents: 2850000, founding_yearly_cents: 28500000, future_monthly_cents: 4050000, future_yearly_cents: 40500000, founding_period_ends_at: null },
      { founding_monthly_cents: 8850000, founding_yearly_cents: 88500000, future_monthly_cents: 12450000, future_yearly_cents: 124500000, founding_period_ends_at: null },
      { founding_monthly_cents: 22350000, founding_yearly_cents: 223500000, future_monthly_cents: 31350000, future_yearly_cents: 313500000, founding_period_ends_at: null },
      { founding_monthly_cents: 44850000, founding_yearly_cents: 448500000, future_monthly_cents: 62850000, future_yearly_cents: 628500000, founding_period_ends_at: null },
      { founding_monthly_cents: 104850000, founding_yearly_cents: 1048500000, future_monthly_cents: 146850000, future_yearly_cents: 1468500000, founding_period_ends_at: null },
    ]
    for (const t of tiers) {
      const pct = (t.future_monthly_cents! - t.founding_monthly_cents) / t.founding_monthly_cents * 100
      expect(pct).toBeGreaterThanOrEqual(30)
      expect(pct).toBeLessThanOrEqual(50)
    }
  })

  it('yearly billing uses the yearly cents column (not monthly * 12)', () => {
    // The yearly price is a separate column, allowing a yearly discount.
    // Starter: ₦28.5k/mo founding, ₦285k/yr founding (2 months free).
    const yearlyCents = STARTER.founding_yearly_cents
    expect(yearlyCents).toBe(28500000)
    expect(yearlyCents).toBeLessThan(STARTER.founding_monthly_cents * 12) // discount
  })
})
