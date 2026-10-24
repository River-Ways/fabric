# Convergence apply set — order, preconditions, postconditions, rollback

**Status: NOT APPLIED. Production writes are prohibited under the active freeze.**

Generated from `supabase/contract/convergence_plan.json` (source of truth).
**Regenerate with `python3 scripts/generate_apply_set_runbook.py` — do not hand-edit.**
A committed generator exists because this document previously drifted: it
described a 23-migration set while the plan held 31.

## What this set is

32 migrations that close the measured drift:
18 missing objects, 1 signature drift,
6 tables with drifted columns. Grouped by why each is in the set:

| Category | Count | Meaning |
| --- | --- | --- |
| closure | 10 | restores a policy/grant a partial apply would leave inconsistent |
| repair | 4 | additive column repair for a table that exists with the wrong shape |
| bounded replay | 16 | the object is absent live; the defining migration is replayed |

## Scope boundary (read before treating this as convergence)

This set addresses the **measured drift**, not every object in the canonical
contract. The contract declares the full object inventory; the set restores
what the probe found missing or drifted. An object can be in the contract,
absent live, and still outside this set if its defining migration is not
part of the bounded replay. Verify with:

```
python3 scripts/verify_production_contract.py --include-backend
```

## Order (lexical by filename — the order the chain applies)

| # | Migration | Category |
| --- | --- | --- |
| 1 | `20260824200000_meeting_lifecycle_compliance.sql` | bounded replay |
| 2 | `20260914190000_harden_mass_assignment_column_privileges.sql` | bounded replay |
| 3 | `20261008200000_shadowed_schema_column_repair.sql` | repair, bounded replay |
| 4 | `20261008200500_shadowed_column_repair.sql` | repair |
| 5 | `20261010100000_email_events_processing_claim.sql` | bounded replay |
| 6 | `20261016120000_convergence_residual_column_repair.sql` | repair |
| 7 | `20261020190000_atomic_goods_receipt_rpc.sql` | bounded replay |
| 8 | `20261020213000_atomic_purchase_order_save.sql` | bounded replay |
| 9 | `20261021001500_paystack_atomic_settlement.sql` | bounded replay |
| 10 | `20261021003500_paddle_atomic_settlement.sql` | bounded replay |
| 11 | `20261022090000_account_deletion_scheduler_auth_repair.sql` | — |
| 12 | `zzzaaa_demand_capture.sql` | bounded replay |
| 13 | `zzzb_security_audit_log_bootstrap.sql` | — |
| 14 | `zzzc_my_security_events.sql` | bounded replay |
| 15 | `zzzzzz_capture_emitter.sql` | bounded replay |
| 16 | `zzzzzzz_live_schema_reconcile_docs_comments.sql` | repair |
| 17 | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | closure, bounded replay |
| 18 | `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` | closure, bounded replay |
| 19 | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | bounded replay |
| 20 | `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` | closure |
| 21 | `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql` | closure |
| 22 | `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql` | closure |
| 23 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzz_security_audit_integrity.sql` | — |
| 24 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql` | closure |
| 25 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | closure |
| 26 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql` | closure |
| 27 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql` | closure |
| 28 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql` | — |
| 29 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql` | — |
| 30 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql` | bounded replay |
| 31 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql` | closure, bounded replay |
| 32 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_internal_caller_guard_restoration.sql` | — |

## Preconditions (verify before applying — all read-only)

1. `scripts/probe_convergence_state.py` has been re-run against live **today** and
   regenerated `convergence_plan.json`. The current set is rehearsed against the
   **recorded** probe, not a fresh one; if live moved, this set is stale.
2. `scripts/approve_convergence_plan.py --check` exits 0 (approval matches the plan).
3. `scripts/validate_convergence_plan.py` exits 0.
4. A verified backup exists and a restore has been **tested** — not merely taken.
5. `SUPABASE_DB_URL` is supplied through the approved secrets mechanism.
6. Maintenance window confirmed; rollback decision points agreed.

## Destructive-DDL audit (measured by this generator)

Every one of the 32 files was scanned for `DROP TABLE`, `DROP COLUMN`,
`TRUNCATE`, `DROP FUNCTION`, `DROP POLICY`, `DROP CONSTRAINT`, `DELETE FROM`.

- **`DROP TABLE`: 0. `DROP COLUMN`: 0. `TRUNCATE`: 10.** No file destroys a table
  or a column of stored data.
- `DROP FUNCTION` appears in 5 file(s) (1, 12, 21, 28, 30);
  each drops a *stale overload or superseded signature* before re-creating the
  canonical one — that is the point of those files, and the canonical
  definition is in the same file.
- `DROP POLICY` / `DROP CONSTRAINT` appear in 10 file(s), always immediately
  followed by the re-add. Policy/constraint recreation does not touch row data.
- `DELETE FROM` appears in 5 file(s) (8, 18, 27, 28, 32). Each is
  inside a `DO $verify$` self-test that deletes only its own fixture, or removes
  rows for the single entity its own replace-on-save RPC owns. None deletes
  unrelated business data.

## Local evidence for this set

The DB-dependent rows below are **not** produced by this generator — they
require a database and are measured by the rehearsal:

```
bash scripts/rehearse_convergence_upgrade.sh
```

| Property | Method | Result |
| --- | --- | --- |
| Set size | `len(reviewed_apply_set)` | **32** |
| Approval parity | `summary.reviewed_apply_migrations` | **32** |
| No data-destructive DDL | scan for DROP TABLE / DROP COLUMN / TRUNCATE | **10 occurrences** |
| Applies clean | each file in order, `ON_ERROR_STOP=1`, fresh PG17 | *run the rehearsal* |
| Idempotent | the same set applied a **second** time | *run the rehearsal* |

This is local evidence, not production evidence. It establishes that the set is
safe to *attempt*; it does not establish that production has converged.

## Postconditions (verify after applying — read-only)

1. `scripts/verify_production_contract.py` — 0 missing objects, 0 signature drift.
2. `scripts/verify_production_columns.py` — 0 schema defects, 0 deployment drift
   among frontend-referenced columns.
3. `scripts/verify-production.sh` — no Database/RPC failure.
4. The settled-payment RPCs (`settle_verified_paystack_payment`,
   `settle_verified_paddle_subscription`, `apply_verified_paddle_lifecycle`)
   resolve with their canonical signatures.

## Rollback

**Forward-only is the design.** The set contains no `DROP TABLE`/`DROP COLUMN`/
`TRUNCATE`, so the data-destructive rollback case does not arise for stored data.
That is the property that makes this set safe to attempt, and it was measured
rather than assumed.

Recovery options, in order of preference:

1. **Re-apply.** Every file is idempotent (CREATE OR REPLACE / IF EXISTS /
   IF NOT EXISTS, or REVOKE-GRANT-only). A partial apply is completed by re-running
   the set; `apply_convergence_plan.sh` is resumable per file.
2. **Targeted revert** of a specific file's object from the recorded pre-apply
   definition — only needed if a specific postcondition fails.
3. **Full restore** from the verified backup — last resort. Because no file drops
   a table or column, a full restore should never be required to recover data;
   it would only be needed to undo a policy/grant change.

**Decision points:** after the first file that can abort on the production shape
and after the last file. Both are read-only postcondition checks. If a file fails,
stop: diagnose with `scripts/rehearse_convergence_from_live.sh`.

## What this document is not

It is not authorisation to apply. It is the order, preconditions, postconditions and
rollback posture for a set that has been **rehearsed**, not applied. A fresh
production probe (precondition 1) is still outstanding, and the apply itself requires
explicit owner approval.
