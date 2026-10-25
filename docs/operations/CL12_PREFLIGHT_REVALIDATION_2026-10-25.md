# CL-12 Preflight Revalidation — 2026-10-25

Read-only. **No production writes.** Establishes that the reviewed set still
matches the live database *today*, which is the precondition the apply procedure
requires ("revalidate the exact reviewed set against that state").

## 1. The live drift set is unchanged

Re-fetched the production contract report against the live project and compared
its enumerated drift to the committed probe artifact that the approval is bound
to.

| Source | missing | signature drift | ok |
|---|---|---|---|
| Committed `probe_artifact.json` (captured 2026-10-24T15:32:14Z) | 18 | 1 | — |
| Fresh `verification_report.json` (2026-10-25) | 18 | 1 | 529 |

Project ref: `kgsgqvatyleetyquffya` (both).

**Enumerated missing sets compared by `(kind, name)`: IDENTICAL.** No object
appeared or disappeared. The signature drift is the same function in both
(`save_meeting_decision`).

This matters because the approval binds the probe artifact's SHA-256. An
unchanged drift set is what makes the existing approval still *current* rather
than stale — and `approve_convergence_plan.py --check` independently confirms it:

```
approval matches the current plan and its bound inputs
```

## 2. The reviewed 32-file set still covers every live drift item

Checked each missing object against the approved set's own SQL, by regex over the
`CREATE TABLE` / `CREATE OR REPLACE FUNCTION` that would define it.

**Coverage: 18/18 missing objects.**

| Kind | Object | Defined in |
|---|---|---|
| table | `comment_attachments` | `20261008200000_shadowed_schema_column_repair.sql` |
| function | `account_deletion_cron_authorized` | `..._account_deletion_cron_auth_rpc_closure.sql` |
| function | `apply_verified_paddle_lifecycle` | `20261021003500_paddle_atomic_settlement.sql` |
| function | `can_export_business_data` | `..._export_authorization_closure.sql` |
| function | `can_export_scoped_data` | `..._export_authorization_closure.sql` |
| function | `deactivate_org_unit` | `..._org_unit_lifecycle_closure.sql` |
| function | `demand_funnel` | `zzzaaa_demand_capture.sql` |
| function | `get_public_booking_availability` | `..._public_booking_tenant_isolation.sql` |
| function | `get_public_booking_context` | `..._public_booking_tenant_isolation.sql` |
| function | `my_security_events` | `zzzc_my_security_events.sql` |
| function | `post_goods_receipt` | `20261020190000_atomic_goods_receipt_rpc.sql` |
| function | `reconcile_email_campaign` | `20261010100000_email_events_processing_claim.sql` |
| function | `record_announcement_view` | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| function | `record_business_capture` | `zzzzzz_capture_emitter.sql` |
| function | `save_draft_purchase_order` | `20261020213000_atomic_purchase_order_save.sql` |
| function | `settle_verified_paddle_subscription` | `20261021003500_paddle_atomic_settlement.sql` |
| function | `settle_verified_paystack_payment` | `20261021001500_paystack_atomic_settlement.sql` |
| function | `staff_hr_sensitive` | `..._staff_directory_field_privacy.sql` |

The signature drift is covered too: `save_meeting_decision` is re-defined in
`20260824200000_meeting_lifecycle_compliance.sql` **and** its stale overload is
dropped in `..._rpc_overload_ambiguity_closure.sql`, both in the set.

## 3. Gap closed: no target-identity guard existed

Steps 2.1–2.3 are satisfied above. Step 2.3 also requires confirming "the target
database identity". Inspection found the apply path pinned the *set*, the
*ordering*, the *coverage* and the *backup acknowledgement* — but nothing bound
the database actually being written to.

The approved snapshot records `project_ref: kgsgqvatyleetyquffya`, yet no script
compared it to `SUPABASE_DB_URL`. A correct, approved set pointed at the wrong
project would have applied without objection.

Closed by `scripts/check_convergence_target_identity.py`, wired into
`apply_convergence_plan.sh` before any connection. It resolves the ref from the
URL host without connecting (direct `db.<ref>.supabase.co`; pooler via the
`postgres.<ref>` user suffix) and **fails closed on an unknown shape** rather
than assuming it is fine. Exit 2 no URL, 4 mismatch, 5 undeterminable; the URL
and password are never printed.

Guard suite: **52/52** (was 47). New cases cover the unconfirmable host, the wrong
project, the password-not-echoed property, and the matching case. Provenance
controls: **8/8**.

## 4. What this does and does not establish

**Establishes:** the reviewed set is still exactly right for the live database
today; every live drift item is covered; the apply path now also refuses a
mismatched or unconfirmable target.

**Does not establish:** convergence. Nothing has been applied. The two P1
prerequisites are still absent (`SUPABASE_DB_URL`, a verified restorable backup),
so the authorized apply has not run and the live database remains at
529 OK / 18 missing / 1 drift.

## 5. The exact next action

Provide `SUPABASE_DB_URL` and a verified restorable backup, then:

```bash
scripts/apply_convergence_plan.sh --dry-run          # validates, lists the 32, touches nothing
SUPABASE_DB_URL=... BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
scripts/verify_live_db.sh
APP_URL=https://app.avenize.com scripts/verify-production.sh
```

Expected: 18 missing → 0, signature drift 1 → 0, `save_meeting_decision` resolving
under the canonical 4-arg signature.
