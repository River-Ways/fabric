# Convergence apply abort — root cause and remediation

**Date:** 2026-10-23
**Candidate:** `integrate/pre-ads-certification-20261023`
**Status:** NO-GO retained. One hard P0 fixed; a bounded residual remains and is now
quantified against the correct baseline.

## The finding that matters

The 34-migration reviewed apply set **could not apply to production at all**. It
aborted on migration 29 of 34, before the payment settlement RPCs were installed.

This was not a test failure. It was a real production-blocking defect that the
rehearsal caught and that no earlier check had exercised.

### Root cause

`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql` is the
final word on `EXECUTE` privileges. It has two halves:

* a REVOKE loop, where every statement is guarded by
  `IF to_regprocedure(<signature>) IS NOT NULL` (52 guards); and
* a self-check loop, which had **no** existence guard.

The self-check called `has_function_privilege(role, target, 'EXECUTE')` for every
one of its 52 targets. On a production shape where six of those signatures are
absent, that call does not return false — it **raises** `UndefinedFunction` and
aborts the entire migration. The REVOKE loop above had already skipped those same
signatures, so the asymmetry was the bug: the file was written to tolerate absent
signatures in one half and not in the other.

### Proof

* Rehearsal, production-shaped database:
  `psql:<stdin>:403: ERROR: function "cost_governor_resolve_plan(uuid)" does not exist`
  — migration 29 never completed; the run reported `applied 34 migrations` only
  because the apply loop is not `ON_ERROR_STOP`.
* Read-only production probe: `has_function_privilege('authenticated',
  'cost_governor_resolve_plan(uuid)','EXECUTE')` raises the same
  `UndefinedFunction`. The abort is real on production, not a rehearsal artefact.

### Why CI never caught it

The sibling test `tests/database/45_privileged_function_exposure_closure.sql` —
emitted by the same generator via `--emit-test` — already carried the existence
guard. Only the `--emit-sql` path omitted it. The test therefore passed while the
migration it guards could not run on the shape it was written for.

### Fix

`scripts/audit_privileged_function_exposure.py` `emit_sql()` now emits the same
existence guard `emit_test()` already emitted:

```sql
IF to_regprocedure(r.target) IS NULL THEN
  CONTINUE;   -- signature absent on this database shape
END IF;
```

The migration was then regenerated through the fixed generator, so the artefact and
its generator stay in lockstep. Diff: 8 lines added to the generator, 8 to the
generated migration. No REVOKE was weakened; the guard only skips signatures that
are absent, and absent signatures cannot leak.

## Verification after the fix

| Check | Result |
|---|---|
| Full chain on fresh PostgreSQL 17 | 502/502 migrations apply cleanly |
| Rehearsal from live drift, migration 29 | now applies; **no abort** |
| Rehearsal, payment RPCs | `settle_verified_paystack_payment`, `settle_verified_paddle_subscription`, `apply_verified_paddle_lifecycle` all present |
| Rehearsal, upgrade hazards | `record_financial_audit` p_event_type / no p_action; `save_meeting_decision` 4-arg — all resolved |
| DB suites, all | 72 passed / 0 failed / 4 skipped |
| DB suites, payment | 9 passed / 0 failed (incl. `06_payment_e2e_closeout`, `07_paystack_atomic_settlement`, `42_paddle_atomic_settlement`) |
| Convergence guard harness | 43 passed / 0 failed |
| Local CI `--pre-payment` | PASS — every executed gate passed |
| Approval snapshot | re-approved; `--check` passes |

The six absent signatures are now tolerated by the closure, and they are absent
from the apply set on purpose: they are named in the committed report's `unknown`
bucket, which exists because absence cannot be proven with a publishable key. The
rehearsal proves the tolerance, not the presence, of those six.

## The bounded residual, against the correct baseline

The apply set converges every object the product calls. It does not converge the
whole contract, and that is unchanged by this fix.

| Measure | Count |
|---|---|
| Residual objects still absent after applying the reviewed set | **72** |
| Of those, claimed by an apply-set migration but still absent | **0** |
| Frontend-referenced among the residual | **0** |
| Edge-function-referenced among the residual | **0** |

**Zero claimed objects remain absent.** That is the load-bearing result: the apply
set does what it claims. The 72 residual objects are the known, uncalled gap the
residual-gap note already documents; they are not a regression and not a failure of
the reviewed set.

Live cron is unaffected: 13 jobs, 0 call a missing function.

## Recommendation: six hardening migrations the set omits

The abort was triggered by six signatures that are absent on production and absent
from the reviewed set. Each has a defining migration in the tree:

| Function | Defining migration | Replay safety |
|---|---|---|
| `enforce_subscription_checkout_rate_limit` | `20260914195000_harden_payment_checkout_rate_limit.sql` | SAFE |
| `enforce_operational_insert_boundary` | `20260914192000_harden_insert_system_fields_v1.sql` | SAFE |
| `enforce_tenant_insert_ownership` | `20260914190000_harden_mass_assignment_column_privileges.sql` | SAFE |
| `reject_goods_receipt_mutation` | `20261020183000_harden_goods_receipt_integrity.sql` | SAFE |
| `run_platform_health_check` | `20260921100000_pg_cron_platform_health_check.sql` | SAFE |
| `scan_all_business_exceptions` | `20261008213000_observer_exception_scan_schedule.sql` | SAFE |

Two matter for this release beyond hygiene: `enforce_subscription_checkout_rate_limit`
is the DB-backed serialized rate limit on the checkout ledger, and
`enforce_operational_insert_boundary` / `enforce_tenant_insert_ownership` block
system-field and mass-assignment tampering. None has a live trigger today, so their
absence is latent, not active.

**This is a recommendation, not a change.** Expanding the reviewed set is a scope
change: it alters the number and identity of migrations the owner must approve. Per
the recorded trap, adding one means editing `SECURITY_REPAIR_MIGRATIONS` in
`scripts/validate_convergence_plan.py`, inserting it into the committed
`convergence_plan.json`, then re-approving — never a wholesale regeneration. That
decision belongs with the owner at Action 3, not with this fix.

The fix above is deliberately orthogonal: it makes the apply set work whether or not
these six are added, so the owner can decide on scope without the abort blocking the
decision.

## Release posture

* **Fixed:** the apply-set abort — a hard P0 that would have halted production
  convergence mid-sequence.
* **Unchanged:** the bounded residual and the missing checkout rate-limit
  enforcement remain, exactly as the residual-gap note describes. The payment path
  is covered; the uncovered security-sensitive objects are still uncovered and are
  still a separate, reviewed second wave.

  The rehearsal measures the residual directly: **72 objects** remain absent after
  applying the reviewed set. The residual-gap note records 79 from the committed
  report, which counts only what a publishable-key probe can name. The two numbers
  describe the same gap at different resolutions; neither is a regression.
* **NO-GO stands.** The apply abort is no longer a blocker. The following are:

  1. **Action 2 not yet performed.** No owner-authorized read-only production probe
     of the current schema has been taken. The rehearsal models the recorded drift;
     it cannot substitute for a fresh probe.
  2. **`settle_verified_paystack_payment` is absent on production** while the
     deployed webhook calls it. Until the reviewed set is applied, a real charge
     settles as 503 and grants no entitlement. This is the P0 the apply set exists
     to fix, and it is only fixed by Action 3.
  3. **A real charge has never succeeded** on production (`payment_transactions`:
     31 rows, all `status=failed`). The final real payment must remain last.

## Artifacts

| Item | Value |
|---|---|
| Candidate commit | `8f18d791dcb20b368a36ade94baa89ae620ebcb9` |
| Candidate tree | `6eb51d4498e17ce6ac83fd09ed0b5d3bcc0b4b56` |
| `convergence_plan.json` sha256 | `c00fa2047dc76a804466c6255284d738d4c80acd3b9a367c97df01cbe6557abf` |
| `convergence_plan.approved.json` sha256 | `177c40f94febceadef92c626c7b8244d395ef1f696103e51bf2bf6125d843766` |
| Reviewed apply set | 34 migrations |
| Closure migration sha256 (new) | `9f75215eb89d4a65…` (was `167e26360d76c101…`) |

The next step is Action 2: a fresh read-only production probe, so the drift the
rehearsal models is confirmed against the live schema before any migration is
approved.
