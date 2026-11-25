# Convergence apply set — order, preconditions, postconditions, rollback

**Status: NOT APPLIED. Production writes are prohibited under the active freeze.**
Generated 2026-10-22T14:01:25.004082+00:00 from
`supabase/contract/convergence_plan.json` (source of truth; regenerate, do not hand-edit).

## What this set is

23 migrations that close the measured live drift:
15 missing objects, 1 signature drift,
6 tables with drifted columns. Grouped by why each is in the set:

| Category | Count | Meaning |
| --- | --- | --- |
| bounded replay | 14 | the object is absent live; the defining migration is replayed |
| repair | 4 | additive column repair for a table that exists with the wrong shape |
| closure | 7 | restores a policy/grant a partial apply would leave inconsistent |
| boundary closure | 1 | org-unit write boundary |

## Order (lexical by filename — the order the chain applies)

Order is not a preference; it is how `scripts/apply_convergence_plan.sh` runs them and
how the planner derives them. Two position-dependent facts:

- `zzzaaa_demand_capture.sql` (11) creates the canonical `demand_funnel`; the
  stale zero-arg overload it must not collide with is dropped by
  `zzzzzzzzzzzzzzzzzzzzzzzzz_demand_funnel_overload_reconciliation.sql`, which
  sorts **after** it. This is why CL-47's signature-qualified grants are load-bearing.
- The `zzzz…` closures sort last so their grants/revokes win over
  `998_create_all_missing_tables.sql`'s blanket `GRANT ... TO authenticated`.

| # | Migration | Category |
| --- | --- | --- |
| 1 | `20260824200000_meeting_lifecycle_compliance.sql` | bounded_replay |
| 2 | `20260914190000_harden_mass_assignment_column_privileges.sql` | bounded_replay |
| 3 | `20261008200000_shadowed_schema_column_repair.sql` | bounded_replay, repair |
| 4 | `20261008200500_shadowed_column_repair.sql` | repair |
| 5 | `20261010100000_email_events_processing_claim.sql` | bounded_replay |
| 6 | `20261016120000_convergence_residual_column_repair.sql` | repair |
| 7 | `20261020190000_atomic_goods_receipt_rpc.sql` | bounded_replay |
| 8 | `20261020213000_atomic_purchase_order_save.sql` | bounded_replay |
| 9 | `20261021001500_paystack_atomic_settlement.sql` | bounded_replay |
| 10 | `20261021003500_paddle_atomic_settlement.sql` | bounded_replay |
| 11 | `zzzaaa_demand_capture.sql` | bounded_replay |
| 12 | `zzzc_my_security_events.sql` | bounded_replay |
| 13 | `zzzzzz_capture_emitter.sql` | bounded_replay |
| 14 | `zzzzzzz_live_schema_reconcile_docs_comments.sql` | repair |
| 15 | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | bounded_replay, closure |
| 16 | `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` | bounded_replay, closure, boundary_closure |
| 17 | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | bounded_replay |
| 18 | `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` | closure |
| 19 | `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql` | closure |
| 20 | `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql` | closure |
| 21 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql` | closure |
| 22 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql` | closure |
| 23 | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql` | residual |

## Preconditions (verify before applying — all read-only)

1. `scripts/probe_convergence_state.py` has been re-run against live **today** and
   regenerated `convergence_plan.json`. The current set is rehearsed against the
   **recorded** probe, not a fresh one; if live moved, this set is stale.
2. `scripts/approve_convergence_plan.py --check` exits 0 (approval matches the plan).
3. `scripts/validate_convergence_plan.py` exits 0.
4. A verified backup exists and a restore has been **tested** — not merely taken.
5. `SUPABASE_DB_URL` is supplied through the approved secrets mechanism.
6. Maintenance window confirmed; rollback decision points agreed.

## Destructive-DDL audit (measured, not asserted)

Every one of the 23 files was scanned for `DROP TABLE`, `DROP COLUMN`,
`TRUNCATE`, `DROP FUNCTION`, `DROP POLICY`, `DROP CONSTRAINT`.

- **`DROP TABLE`: 0. `DROP COLUMN`: 0. `TRUNCATE`: 0.** No file destroys a table
  or a column of stored data.
- `DROP FUNCTION` appears in 4 files (1, 11, 19, 23); each drops a *stale overload
  or superseded signature* before re-creating the canonical one — that is the
  point of those files, and the canonical definition is in the same file.
- `DROP POLICY` / `DROP CONSTRAINT` appear in 9 files, always immediately followed
  by the re-add. Policy/constraint recreation does not touch row data.
- `DELETE FROM` appears in 3 files. Two (#22, #23) are **inside `DO $verify$`
  self-test blocks** that create their own org/business fixture and delete only
  that fixture. One (#8) deletes `purchase_order_items` for a single PO as part of
  its own replace-on-save RPC. None deletes unrelated business data.

Per-file detail: `docs/operations/CONVERGENCE_APPLY_SET_2026-10-22.json`.

## Local evidence for this set (measured on the committed tree)

| Property | Method | Result |
| --- | --- | --- |
| Applies clean | each file in order, `ON_ERROR_STOP=1`, fresh postgres:15 | **23/23, 0 failures** |
| Idempotent | the same 23 applied a **second** time | **23/23, 0 failures** |
| No data-destructive DDL | scan for DROP TABLE / DROP COLUMN / TRUNCATE | **0 occurrences** |
| CL-47 class closed | scan for unqualified `GRANT`/`REVOKE ON FUNCTION <name>` where `<name>` is overloaded in the applied DB | **0 of 32 overloaded names** |
| Postcondition objects resolve | count `pg_proc` rows per previously-missing function | all present; `can_export_scoped_data` has 2 overloads, both **intentional and contracted** (single-arg and `(uuid, text)`), and the frontend calls the 2-named-arg form, which is unambiguous |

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

**Decision points:** after file 11 (the CL-47 hazard — the first file that can abort
on the production shape) and after the last file. Both are read-only postcondition
checks. If file 11 fails, stop: the failure is the CL-47 class and is diagnosed by
`scripts/rehearse_convergence_from_live.sh`.

## What this document is not

It is not authorisation to apply. It is the order, preconditions, postconditions and
rollback posture for a set that has been **rehearsed**, not applied. A fresh
production probe (precondition 1) is still outstanding, and the apply itself requires
explicit owner approval.
