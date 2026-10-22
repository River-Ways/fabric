# Production contract convergence — residual gap reconciliation

**Date:** 2026-10-22
**Method:** read-only. Live PostgREST probe via `scripts/verify_production_contract.py`
(publishable key self-calibrated from the deployed bundle) cross-referenced against
`supabase/contract/production_contract.json` (1 214 canonical objects) and the
reviewed bounded apply set in `docs/operations/CONVERGENCE_APPLY_SET_2026-10-22.json`.
No production write was attempted (freeze active).

## The number that matters

| Measure | Count |
|---|---|
| Canonical objects in the contract | 1 214 |
| **OK on live** | **1 006** |
| Missing on live | 97 |
| Signature drift | 2 |
| Unknown (not confirmable read-only) | 109 |

The earlier "7 objects missing" figure was measured against a narrower object
set. Against the whole contract the honest live figure is **97 missing / 2 drift**.

## Does the bounded apply set close the gap?

The reviewed bounded set is **23 migrations** declaring **15 closure targets**.

| Measure | Count |
|---|---|
| Missing objects **covered** by the bounded set | 16 |
| **Residual** (not covered by the bounded set) | **81** |

So the bounded set does **not** converge the whole contract. That is the
decisive finding, and it changes the release posture: replaying the bounded set
alone leaves 81 objects absent.

## But every object the product actually calls is covered

Splitting the 97 missing by `frontend_referenced` (does any `.from()`/`.rpc()`/
`storage.from()` in `src/` reference it?):

| Class | Count |
|---|---|
| Missing **and frontend-referenced** | **11** |
| Missing and **not** frontend-referenced | 86 |
| Signature drift **and frontend-referenced** | 2 |

**All 11 frontend-referenced missing objects are inside the bounded set — 0 uncovered.**
**Both signature-drift items are inside the bounded set — 0 uncovered.**

| Object | Kind | Covered by |
|---|---|---|
| `comment_attachments` | table | `20261008200000_shadowed_schema_column_repair.sql` |
| `can_export_business_data` | function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| `can_export_scoped_data` | function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| `deactivate_org_unit` | function | `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` |
| `demand_funnel` | function | `zzzaaa_demand_capture.sql` |
| `my_security_events` | function | `zzzc_my_security_events.sql` |
| `post_goods_receipt` | function | `20261020190000_atomic_goods_receipt_rpc.sql` |
| `record_announcement_view` | function | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| `record_business_capture` | function | `zzzzzz_capture_emitter.sql` |
| `save_draft_purchase_order` | function | `20261020213000_atomic_purchase_order_save.sql` |
| `staff_hr_sensitive` | function | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| `record_financial_audit` (drift) | function | `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql` |
| `save_meeting_decision` (drift) | function | `20260824200000_meeting_lifecycle_compliance.sql` |

## The 81 residual objects

**0 of the 81 are frontend-referenced.** All 81 defining migrations are present
in the repository chain (`file-present: 81`, `FILE-ABSENT: 0`). 40 are
security-sensitive.

By defining migration (all zero frontend references):

| Migration | Objects |
|---|---|
| `039_operations_backbone.sql` | 15 |
| `20260824170000_cost_governor.sql` | 9 |
| `023_company_home_blocks.sql` | 9 |
| `040_payments_email_whatsapp.sql` | 7 |
| `zz_rpc_role_authorization_closure.sql` | 6 |
| `037_analytics_events_system.sql` | 5 |
| `038_critical_infrastructure.sql` | 4 |
| `109_event_catalog_completion_and_repairs.sql` | 4 |
| `999_security_fixes.sql` | 3 |
| 16 further migrations | 1–2 each |

**Interpretation.** These are tables and functions the product does not
currently call. They are latent capability gaps, not broken screens. Two
consequences:

1. They do **not** block the advertising gate on their own — no user journey
   reaches them.
2. They must **not** be silently ignored either. A feature that starts calling
   one of them would fail at runtime, and 40 of them are authorization-relevant.
   They belong to a **second, separately-reviewed convergence wave**, not to the
   bounded set whose review scope was the 11 live-referenced objects.

## Signature drift detail (both covered)

`record_financial_audit` — manifest declares `p_event_type`; live has `p_action`.
`CREATE OR REPLACE FUNCTION` cannot rename a parameter, so a bare replay aborts;
the bounded set uses a guarded DROP-then-CREATE (CL-46).

`save_meeting_decision` — manifest declares a 4-arg signature; live is 3-arg.
`src/lib/businessOS.ts` calls it with exactly the three names live accepts. The
bounded set drops the stale overload (CL-49 family).

## The 109 "unknown" bucket

99 functions classified `UNREACHABLE` and 10 storage buckets. `UNREACHABLE` is a
probe limitation: an empty-body RPC probe returns `PGRST202` for **any** function
with required parameters, so absence cannot be inferred from it. The buckets are
not probeable with a publishable key. **10 of the 109 are frontend-referenced**
(9 buckets + `staff_visible_birthdays`); `staff_visible_birthdays` is covered by
`zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`. The buckets require a
`storage.buckets` read the anon key cannot perform — a service-role probe is
needed to close this bucket, and it is read-only.

## Edge functions

36 functions probed, **0 unhealthy** after excluding `maxkb-knowledge` (deferred
by design) and `export-business-data` (`BROWSER-UNREACHABLE` — no browser-origin
call path, which is correct for a service-key function).

## What this means for the release decision

- **The bounded apply set is sufficient for every object the product currently
  calls.** 11/11 frontend-referenced missing + 2/2 drift are covered.
- **It is not sufficient to converge the whole contract.** 81 objects remain,
  all currently uncalled, 40 security-sensitive.
- Therefore: applying the bounded set should be described as *"restores every
  live-referenced contract object"*, **not** as *"production fully converged"*.
  Those are different claims and only the first is supported by this evidence.

## Required to close

1. `SUPABASE_DB_URL` — to apply the bounded set (the release-critical half).
2. A separately-reviewed second wave for the 81 residual objects, prioritised by
   the 40 security-sensitive ones, if the product is intended to use those
   features.
3. A service-role read-only probe to resolve the 109 unknown (99 functions + 10
   buckets). Absence cannot be proven with a publishable key.
