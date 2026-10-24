# CL-56 reconciliation — review packet (2026-10-23)

For the primary developer. **Do not apply to production from this packet.**
Branch `reconcile/pre-ads-final-fail-closed`, commit `61098556`.

## 1. What is proposed for review

| File | Change |
|---|---|
| `scripts/rehearse_convergence_from_live.sh` | 3 defects: plan-file selection, zero-arg overload comparison, `kind=bucket` handling |
| `scripts/test_convergence_guards.sh` | 2 guards used the committed plan as their stale fixture |
| `supabase/contract/convergence_plan.json` | 23 -> 29 migrations, 15 -> 19 targets |
| `supabase/contract/convergence_plan.approved.json` | re-approved, sha256 pins regenerated |
| `docs/operations/CONVERGENCE_PLAN_COVERAGE_DEFECT_2026-10-23.md` | the CL-56 write-up |

## 2. Reconciliation against the competing apply-set

`docs/operations/CONVERGENCE_APPLY_SET_2026-10-22.json` lists 23 migrations. The
current plan is a **strict superset**: 6 added, **0 removed**. The 6 additions are
exactly the security repairs the 10-22 document predates:

```
+ 20261022090000_account_deletion_scheduler_auth_repair.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql
+ zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql
```

All 6 are present in `reviewed_apply_set` **and** hash-pinned. Verified by
recomputing each sha256 against the file on disk.

## 3. Provenance weakness the reviewer must weigh

The plan is derived from `supabase/contract/verification_report.json`, which is
**gitignored** and therefore not reproducible from the repository. Its only
in-repo regeneration path, `scripts/reconstruct_convergence_reports.py`, reads
`convergence_plan.json` itself — plan -> report -> plan. That is circular, and
the script's own docstring says so:

> This is NOT a substitute for a live probe. Reconstructed reports must be
> replaced by a fresh `scripts/probe_convergence_state.py` run before the set is
> applied to production.

**Consequence:** the 29-migration set cannot be re-derived from the committed
tree alone. It must be re-derived from a fresh live probe against the final
candidate, then re-reviewed and re-approved. Treat the current pins as valid
only for the tree state they were taken from.

## 4. Live probe, re-run read-only (self-calibrated from `app.avenize.com`)

| | Count |
|---|---|
| Objects ok | 10 |
| Missing | 18 |
| Signature drift | 1 |
| Unreachable/unknown | 529 |
| Edge functions missing | 1 |

The plan records 20 missing objects; the live probe reports 18. The two
differences are `files` and `staff_visible_birthdays`:

- `files` — direct probe returns **HTTP 200**, so the bucket is present. The
  probe's bucket check does not observe it.
- `staff_visible_birthdays` — direct probe returns **HTTP 404 / PGRST202**,
  so it is genuinely absent from the live schema cache.

Both are covered by the plan, so this does not narrow coverage. It does mean
**the plan's missing-object count and the live probe disagree by 2**, and the
counts should not be quoted interchangeably. `demand_funnel` appears in the plan
but not the fresh probe, consistent with its zero-arg overload having been
retired by CL-47.

**The live probe result was obtained during this session. It is not a committed
artifact and will go stale.**

## 5. Two corrections to my own earlier report

Recorded so the reviewer does not inherit overstated claims:

1. **"Plan regeneration is deterministic" was a false positive.** The check
   compared the file before and after `plan_migration_convergence.py` and saw no
   diff. But the planner was exiting **2 (REFUSED — placeholder reports)** and
   writing nothing, which also produces no diff. Determinism was never
   demonstrated. The correct statement: *the planner refuses to regenerate from
   the committed placeholder reports at all.*
2. **The rehearsal's 71 assertions are real, but the plan they were rehearsed
   against has the provenance weakness in section 3.** The rehearsal proves the
   29 files apply cleanly and recover the recorded drift on a production-shaped
   clone. It does not prove the 29-file set is the complete set for the live
   database at apply time.

Also noted: during investigation I briefly overwrote
`convergence_plan.json` and `column_drift_report.json` by running the planner
against the refreshed report. Both were restored with `git checkout --` and
verified byte-identical to HEAD. The working tree is clean.

## 6. What is NOT established

- No production write of any kind. The live probe is read-only HTTP.
- No backup/restore rehearsal.
- No integration with the other convergence work on the same candidate.
- The corrected plan is not applied, and the deployed booking/tenant-isolation
  journeys are unverified against live.

## 7. Requested review

1. Confirm the three rehearsal fixes are correct, especially that the approved
   plan is the right file to rehearse.
2. Confirm the two guard fixtures now test the rule rather than the repo state.
3. Decide whether the provenance weakness in section 3 blocks integration, or
   whether a fresh probe + re-approval on the integrated candidate is sufficient.
4. Regenerate the plan from the final verification report after integration and
   confirm all 6 security repairs survive.
