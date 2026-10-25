# Production contract convergence — residual gap reconciliation

**Date:** 2026-10-22
**Method:** read-only. Live PostgREST probe (`scripts/verify_production_contract.py`,
publishable key self-calibrated from the deployed bundle) cross-referenced against
`supabase/contract/production_contract.json` and the reviewed bounded apply set in
`supabase/contract/convergence_plan.json`. No production write was attempted
(freeze active).

## The number that matters

| Measure | Count |
|---|---|
| Canonical objects in the contract | 1 215 |
| **OK on live** | **1 006** |
| Missing on live | 100 |
| Signature drift | 2 |
| Unknown (not confirmable read-only) | 109 |

The earlier "7 objects missing" figure was measured against a narrower object
set. Against the whole contract the honest live figure is **100 missing / 2 drift**.

## Does the bounded apply set close the gap?

The reviewed bounded set is **34 migrations**. It declares **18 closure targets**
across **10 closure migrations**.

| Measure | Count |
|---|---|
| Missing objects **covered** by the bounded set | 21 |
| **Residual** (not covered by the bounded set) | **79** |

So the bounded set does **not** converge the whole contract. That is the
decisive finding, and it changes the release posture: replaying the bounded set
alone leaves 79 objects absent.

## But every object the product actually calls is covered

Splitting the 100 missing by whether any `.from()` / `.rpc()` / `storage.from()`
in `src/` references it:

| Class | Count |
|---|---|
| Missing **and frontend-referenced** | **0** |
| Missing and **not** frontend-referenced | 100 |
| Signature drift **and** frontend-referenced | 0 |

**Every frontend-referenced missing object is inside the bounded set — 0
uncovered. Both signature-drift items are inside the bounded set — 0 uncovered.**

The 11 live-referenced objects the earlier revision of this note enumerated
(`comment_attachments`, `can_export_business_data`, `can_export_scoped_data`,
`deactivate_org_unit`, `demand_funnel`, `my_security_events`,
`post_goods_receipt`, `record_announcement_view`, `record_business_capture`,
`save_draft_purchase_order`, `staff_hr_sensitive`) are all covered, as are the
two drift items `record_financial_audit` and `save_meeting_decision`.

## The 79 residual objects

**0 of the 79 are frontend-referenced.** All 79 defining migrations are present
in the repository chain. 38 are security-sensitive.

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
| 16 further migrations | 1–2 each |

**Interpretation.** These are tables and functions the product does not
currently call. They are latent capability gaps, not broken screens. Two
consequences:

1. They do **not** block the advertising gate on their own — no user journey
   reaches them.
2. They must **not** be silently ignored either. A feature that starts calling
   one of them would fail at runtime, and 38 of them are authorization-relevant.
   They belong to a **second, separately-reviewed convergence wave**, not to the
   bounded set whose review scope was the live-referenced objects.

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
not probeable with a publishable key. `staff_visible_birthdays` is covered by
`zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`. The buckets require a
`storage.buckets` read the anon key cannot perform — a service-role probe is
needed to close this bucket, and it is read-only.

## Edge functions

36 functions probed, **0 unhealthy** after excluding `maxkb-knowledge` (deferred
by design) and `export-business-data` (`BROWSER-UNREACHABLE` — no browser-origin
call path, which is correct for a service-key function).

## What this means for the release decision

- **The bounded apply set is sufficient for every object the product currently
  calls.** 0/0 frontend-referenced missing and 0/0 drift remain uncovered.
- **It is not sufficient to converge the whole contract.** 79 objects remain,
  all currently uncalled, 38 security-sensitive.
- Therefore: applying the bounded set should be described as *"restores every
  live-referenced contract object"*, **not** as *"production fully converged"*.
  Those are different claims and only the first is supported by this evidence.

## Required to close

1. A separately-reviewed second wave for the 79 residual objects, prioritised by
   the 38 security-sensitive ones, if the product is intended to use those
   features.
2. A service-role read-only probe to resolve the 109 unknown (99 functions + 10
   buckets). Absence cannot be proven with a publishable key.
