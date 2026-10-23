# CL-12 step 3 — object/definition/plan reconciliation on release/pre-ads-combined

**Baseline:** `release/pre-ads-combined` (PR #610) · **Production writes: 0** · **No approval regenerated**

The owner directed that a convergence plan cannot be complete unless its source
branch contains every definition it is meant to restore, and that certification
requires three dimensions jointly: definition completeness x plan completeness x
effective privilege posture. This records all three on the chosen baseline.

## Dimension 1 — definition completeness: COMPLETE (100/100)

Every one of the 100 live-missing objects has a defining migration present in
the tree:

```
defined in-tree: 100/100
undefined:       0
```

This is the dimension `main` **failed**. On `main`, 10 objects (the Paddle and
Paystack atomic-settlement functions, atomic goods receipt, atomic purchase-order
save, and four closures) had no defining migration at all. On
`release/pre-ads-combined` all 23 defining migrations for the 79 objects the plan
omits exist on the branch.

**Conclusion:** the owner's branch-selection decision is confirmed as necessary
and sufficient for this dimension. Definitions are complete here and were not on
`main`.

## Dimension 2 — plan completeness: INCOMPLETE (21/100)

The committed plan restores 21 of the 100 live-missing objects. 79 remain
uncovered (41 tables, 37 functions, 1 view) across 23 defining migrations.

### The committed plan is STALE — this is the actionable defect

The plan's own summary and the live verification report in the same tree
disagree:

| artifact | missing objects | reviewed migrations | plan items |
|---|---|---|---|
| `convergence_plan.json` (committed) | **18** | **31** | 25 |
| `verification_report.json` (same tree) | **100** | — | — |
| plan regenerated from that report | **100** | **58** | 108 |

Regenerating the plan from the committed report yields **100 missing / 58
reviewed**, not 18/31. The committed plan is a strict subset: 27 files appear in
the regenerated plan and none appear only in the committed one.

**So the recorded "31 SHA-pinned reviewed migrations" describes a plan built
against an earlier, smaller missing-object list.** The 31/31 rehearsal is
therefore a valid rehearsal of the 31 files it names, and says nothing about the
79 objects it omits. That is the same shape as the earlier 20/100 finding, now
confirmed on the owner-preferred branch.

## Dimension 3 — effective privilege posture: DEFECTIVE in both plans

The deny-all privilege closure is absent from the committed plan **and from the
regenerated one**:

```
deny_all_table_privilege_closure   committed=False   regenerated=False
998 blanket GRANT                   committed=False   regenerated=True
```

The regenerated plan therefore **adds** the blanket `GRANT ... ON ALL TABLES ...
TO authenticated` (998 line 839) while still omitting the closure that revokes
it on deny-all tables. Applying it leaves `authenticated` holding `arwd` on the
11 intentionally-deny-all tables — which fails the owner's own structural test
`40_cl12_table_rls_intent.sql`, whose `has_table_privilege` assertions require
those privileges to be absent.

This is a **generator-level** gap, not a branch-level one: `plan_migration_convergence.py`
selects migrations by whether they define a missing object. The closure defines
no object, so no amount of regenerating will include it. It must be added by an
explicit rule, not by re-running the planner.

## Cross-dimension verdict

| dimension | `main` | `release/pre-ads-combined` |
|---|---|---|
| definition completeness | FAIL (90/100) | **PASS (100/100)** |
| plan completeness | FAIL | FAIL (21/100; plan stale) |
| privilege posture | FAIL (closure absent) | **FAIL (closure absent)** |

Two of three dimensions still fail on the preferred branch. The branch choice
fixed exactly one — the one it was chosen to fix. **The package is not
certifiable yet**, and the blockers are now precisely located:

1. **Regenerate the plan** from the current report (31 -> 58 files) so the
   reviewed set matches the 100 objects actually missing. Do not regenerate the
   approval hash until the full combined tree is reviewed, per the owner's
   direction.
2. **Add the deny-all privilege closure to the plan by explicit rule.** The
   planner cannot discover it; a plan-completeness check must assert the closure
   is present whenever a blanket-grant migration is.
3. **Reconcile #604's later commits** (see §Branch divergence) before regenerating
   anything, so the 58-file set is computed from a tree that contains them.

## Branch divergence (#610 vs #604) — must be reconciled first

PR #610 merged #604 at `4026f99`, but #604 has advanced **20 commits** since the
merge base `6f79ad1`. #610 has 12 commits #604 lacks; #604 has 20 #610 lacks.

**Two migrations exist on #604 and are absent from #610:**

- `20261023120000_finance_actor_attribution_repair.sql` (P0 finance actor
  attribution in three functions)
- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_gamification_rpc_ambiguity_repair.sql`

Both are definition-bearing. Because dimension 1 is "does the branch contain the
definitions", these must be integrated before the plan is regenerated — otherwise
the regenerated plan will be computed against an incomplete tree and will need
regenerating again. The owner's instruction to reconcile individually rather than
blind-merge is correct: #604 also carries test and doc commits that may supersede
#610's versions of the same files.

## What was done in this step

- Pinned `release/pre-ads-combined` at `a2caa33` (**note:** the branch has moved
  past the owner-cited `f4b7b173`; `f4b7b173` is an ancestor, and the current
  head adds the CL-52 plan-summary invariant and CL-53 scope ledger).
- Created `integrate/cl12-into-610` from that head and integrated the four CL-12
  artifacts (test 40, test 41, the gate generator, and its 12 unit tests) —
  verified **12/12 pass on #610's tree** and the generator runs cleanly there.
- Measured all three dimensions above.
- Restored the committed plan unmodified after the offline regeneration probe.

## Limitations

- The regenerated 58-file plan was produced offline from the committed report and
  then discarded; it is evidence about staleness, not a reviewed artifact.
- #604's 20 later commits were inventoried by commit and migration filename, not
  applied. Their interaction with #610's versions of shared files is unassessed.
- No PG17 replica run was performed in this step; the replica still holds only the
  13-table fixture. Step 4 requires a production-faithful replica.
