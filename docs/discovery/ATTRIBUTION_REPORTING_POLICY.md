# Attribution reporting policy

Three different questions get confused when one number is shown. They are
measured separately and must be reported separately.

| Measure | Question it answers | Status |
|---|---|---|
| **Attribution integrity** | Is the code path from capture to ledger to rollup to screen intact and correctly guarded? | Proven — audit trace + contract tests |
| **Attribution coverage** | What share of real customer journeys carries attribution at all? | Unmeasured — needs real traffic |
| **Revenue completeness** | Does the figure account for all business revenue? | Not established — the rollup counts one provider |

## Rules

1. A Paystack-attributed conversion must never be presented as total Avenize
   revenue. The card title names the provider it counts.
2. Coverage gaps stay visible where the number is read: cross-device and offline
   conversions land in the direct/unattributed bucket, and the interface says so.
3. Removing either caveat fails CI. `tests/frontend/lib/attributionReporting.test.ts`
   asserts that the title names the provider, that the note states the
   cross-device/offline and not-total-revenue limits, and that the page renders
   both.
4. "Attribution works" means integrity only. Coverage is a market question
   answered by real traffic, not by a passing test suite.

## Scope of the claim

`attribution_revenue` (latest definition `20260925160000`) is membership-guarded,
business-scoped, revokes `public`/`anon`, and excludes end-to-end test activity
into a separate `test_revenue` bucket. Those are integrity properties. They say
nothing about how much real revenue the figure captures.
