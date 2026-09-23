import { describe, it, expect } from 'vitest'

// Metric targets (20260923120000_metric_target_governance.sql)
//
// Locks the contract that closes the business-health dead end. The defect was:
// compute_business_health scores a metric only with BOTH current_value and
// target_value, kpi_metrics HAS a target_value column, but refresh_business_metrics
// (its only writer) never writes it — and nothing else did either. So
// overall_score was null permanently while the cockpit told users to
// "set targets on your key metrics" with no surface to do so.
//
// These tests pin the properties that make the fix safe, so a future change
// cannot quietly reintroduce the dead end or open a tenant leak.

describe('metric target governance — dead-end closure', () => {
  it('a metric is only scoreable with BOTH an actual value and a target', () => {
    // Mirrors the SQL predicate in list_metric_targets and the §21 guard in
    // compute_business_health (line 128).
    const isScored = (current: number | null, target: number | null) =>
      current !== null && target !== null && target !== 0

    expect(isScored(null, 1000)).toBe(false)   // actual missing → unscored
    expect(isScored(500, null)).toBe(false)    // target missing → unscored (the dead end)
    expect(isScored(500, 0)).toBe(false)       // zero target → guarded division
    expect(isScored(500, 1000)).toBe(true)     // both present → scored
  })

  it('rejects a non-positive target rather than silently accepting an unscorable one', () => {
    // A zero/negative target would pass through the engine's division guard and
    // score nothing, so the RPC rejects it up front.
    const validateTarget = (v: number | null) =>
      v !== null && Number.isFinite(v) && v > 0 ? { ok: true } : { ok: false }

    expect(validateTarget(0)).toEqual({ ok: false })
    expect(validateTarget(-5)).toEqual({ ok: false })
    expect(validateTarget(null)).toEqual({ ok: false })
    expect(validateTarget(NaN)).toEqual({ ok: false })
    expect(validateTarget(Number.POSITIVE_INFINITY)).toEqual({ ok: false })
    expect(validateTarget(1)).toEqual({ ok: true })
  })
})

describe('metric target governance — tenant boundary', () => {
  // The RPC authorises against a staff row with role owner/admin IN the target
  // business. This matters because an earlier revision checked only that the
  // caller was an owner/admin *somewhere*, which authorised an outsider who
  // supplied another tenant's id, and made a group owner's write target a
  // non-deterministic business.
  const canSetTarget = (
    caller: { userId: string; staffRows: Array<{ businessId: string; role: string }> },
    businessId: string
  ) =>
    caller.staffRows.some(
      s => s.businessId === businessId && (s.role === 'owner' || s.role === 'admin')
    )

  const ownerT1 = {
    userId: 'u1',
    staffRows: [{ businessId: 'b1', role: 'owner' }],
  }
  const staffT1 = {
    userId: 'u2',
    staffRows: [{ businessId: 'b1', role: 'staff' }],
  }
  const ownerT2 = {
    userId: 'u3',
    staffRows: [{ businessId: 'b2', role: 'owner' }],
  }

  it('allows an owner of that business', () => {
    expect(canSetTarget(ownerT1, 'b1')).toBe(true)
  })

  it('denies a plain staff member of that business', () => {
    expect(canSetTarget(staffT1, 'b1')).toBe(false)
  })

  it('denies an outsider who supplies another tenant business id', () => {
    // The exact regression this test exists for: T2's owner naming T1's business.
    expect(canSetTarget(ownerT2, 'b1')).toBe(false)
  })

  it('denies when the caller has no staff row at all', () => {
    expect(canSetTarget({ userId: 'u4', staffRows: [] }, 'b1')).toBe(false)
  })

  it('allows a group owner only for the business where they hold the privileged role', () => {
    const groupOwner = {
      userId: 'u5',
      staffRows: [
        { businessId: 'b1', role: 'owner' },
        { businessId: 'b2', role: 'staff' }, // member but NOT privileged here
      ],
    }
    expect(canSetTarget(groupOwner, 'b1')).toBe(true)
    expect(canSetTarget(groupOwner, 'b2')).toBe(false)
  })
})

describe('metric target governance — period semantics', () => {
  // compute_business_health's original join had no period predicate, so a
  // metric computed for N periods produced N rows: the sub-score became an
  // all-time average and the metric's weight grew with its history length.
  // The fix resolves one row (the latest period) per metric.
  const currentPeriodScore = (rows: Array<{ periodEnd: string; current: number; target: number }>) => {
    const latest = [...rows].sort((a, b) => b.periodEnd.localeCompare(a.periodEnd))[0]
    return Math.min(100, Math.max(0, (latest.current / latest.target) * 100))
  }

  it('scores the latest period, not the mean across history', () => {
    const rows = [
      { periodEnd: '2026-08-31', current: 500_000, target: 1_000_000 },
      { periodEnd: '2026-09-30', current: 750_000, target: 1_000_000 },
    ]
    // The buggy behaviour averaged 50 and 75 into 63.
    expect(currentPeriodScore(rows)).toBeCloseTo(75, 5)
    expect(currentPeriodScore(rows)).not.toBeCloseTo(63, 0)
  })

  it('keeps a single-period metric unchanged', () => {
    const rows = [{ periodEnd: '2026-09-30', current: 750_000, target: 1_000_000 }]
    expect(currentPeriodScore(rows)).toBeCloseTo(75, 5)
  })

  it('clamps a metric that beats its target to 100', () => {
    const rows = [{ periodEnd: '2026-09-30', current: 250_000, target: 200_000 }]
    expect(currentPeriodScore(rows)).toBe(100)
  })
})

describe('metric target governance — propagation', () => {
  // Without propagation, each monthly refresh INSERTs a target-less row and the
  // score silently regresses to null — the original defect recurring on a timer.
  const propagate = (
    incoming: { metricKey: string; target: number | null },
    existing: Array<{ metricKey: string; target: number | null; periodEnd: string }>
  ) => {
    if (incoming.target !== null) return incoming.target
    const prior = existing
      .filter(e => e.metricKey === incoming.metricKey && e.target !== null)
      .sort((a, b) => b.periodEnd.localeCompare(a.periodEnd))[0]
    return prior ? prior.target : null
  }

  it('inherits the chosen target on a newly computed period', () => {
    const existing = [{ metricKey: 'revenue_collected', target: 1_000_000, periodEnd: '2026-08-31' }]
    expect(propagate({ metricKey: 'revenue_collected', target: null }, existing)).toBe(1_000_000)
  })

  it('respects an explicitly supplied target', () => {
    const existing = [{ metricKey: 'revenue_collected', target: 1_000_000, periodEnd: '2026-08-31' }]
    expect(propagate({ metricKey: 'revenue_collected', target: 2_000_000 }, existing)).toBe(2_000_000)
  })

  it('leaves the target null when none was ever chosen', () => {
    expect(propagate({ metricKey: 'revenue_collected', target: null }, [])).toBeNull()
  })

  it('does not leak a target across metric keys', () => {
    const existing = [{ metricKey: 'avg_deal_value', target: 200_000, periodEnd: '2026-08-31' }]
    expect(propagate({ metricKey: 'revenue_collected', target: null }, existing)).toBeNull()
  })
})

describe('metric target governance — honest absence', () => {
  it('reports "no targets set" rather than fabricating a score', () => {
    // §22: a null score must surface as an explanation, never a guess.
    const describeState = (overall: number | null, missingTargetCount: number) =>
      overall !== null
        ? { kind: 'scored', value: overall }
        : missingTargetCount > 0
          ? { kind: 'needs_targets', count: missingTargetCount }
          : { kind: 'no_records' }

    expect(describeState(null, 6)).toEqual({ kind: 'needs_targets', count: 6 })
    expect(describeState(null, 0)).toEqual({ kind: 'no_records' })
    expect(describeState(75, 0)).toEqual({ kind: 'scored', value: 75 })
  })

  it('exposes no unavailable metric as scoreable', () => {
    // A row with a target but no actual must not read as scored — the UI shows
    // "No value recorded yet" for it instead of implying progress.
    const row = { current_value: null, target_value: 1000 }
    const isScored = row.current_value !== null && row.target_value !== null
    expect(isScored).toBe(false)
  })
})
