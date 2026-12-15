# Production reconciliation — read-only probe

**Probe run 2026-10-22T14:15:41.801646+00:00** against `https://app.avenize.com` → live Supabase
`https://kgsgqvatyleetyquffya.supabase.co`, self-calibrating the publishable key
from the deployed bundle. **No credentials used. No writes. The freeze is intact.**

## Verdict

`RESULT: NOT READY (2 failing checks)` — Database/RPC and Database columns.
Everything else passes.

| Check | Result |
| --- | --- |
| Auth | PASS — health endpoint reachable |
| Database/RPC | **FAIL** — 15 missing objects, 1 signature drift |
| Database columns | **FAIL** — 16 columns across 6 tables |
| Payments | PASS — 4 RPCs present; subscription-management, paystack-webhook, paystack-verify reachable; retired subscription-checkout is an inert HTTP 410 tombstone |
| Email | PASS — queue_email present; email-service, resend-webhook, send-welcome-email reachable |
| Frontend | PASS — SPA shell served |

Edge functions: **35 of 36 DEPLOYED.** The only absence is `maxkb-knowledge`,
which is the deliberately deferred optional integration.

## The finding that matters: the recorded plan is current

The concern before probing was that `convergence_plan.json` was built from an
older probe and might be stale. **It is not.** Live drift is an exact match:

| Set | Recorded plan | Live probe | Match |
| --- | --- | --- | --- |
| Missing objects | 15 | 15 | **identical, by name** |
| Column-drift tables | 6 | 6 | **identical, by name** |
| Signature drift | 1 (`save_meeting_decision`) | 1 | match |
| Column-drift kind | — | all `DEPLOYMENT_DRIFT` | no `SCHEMA_DEFECT` |

Measured directly: `plan_missing == live_missing` → `True`, with empty symmetric
difference in both directions. So precondition 1 of the apply runbook
("re-run the probe, the set may be stale") is **satisfied as of this probe** —
the 23-migration set still addresses exactly what is live.

## The 15 missing objects

Every one is `SECURITY_REPAIR_REQUIRED` except one auto-repairable table.
None is a plain missing table the app forgot to create — they are functions
whose absence breaks a specific journey.

| Object | Kind | Defined in | Security-sensitive |
| --- | --- | --- | --- |
| `comment_attachments` | table | `20261008200000_shadowed_schema_column_repair.sql` | no |
| `apply_verified_paddle_lifecycle` | function | `20261021003500_paddle_atomic_settlement.sql` | yes |
| `can_export_business_data` | function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | yes |
| `can_export_scoped_data` | function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | yes |
| `deactivate_org_unit` | function | `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` | yes |
| `demand_funnel` | function | `zzzaaa_demand_capture.sql` | yes |
| `my_security_events` | function | `zzzc_my_security_events.sql` | yes |
| `post_goods_receipt` | function | `20261020190000_atomic_goods_receipt_rpc.sql` | yes |
| `reconcile_email_campaign` | function | `20261010100000_email_events_processing_claim.sql` | yes |
| `record_announcement_view` | function | `20260914190000_harden_mass_assignment_column_privileges.sql` | yes |
| `record_business_capture` | function | `zzzzzz_capture_emitter.sql` | yes |
| `save_draft_purchase_order` | function | `20261020213000_atomic_purchase_order_save.sql` | yes |
| `settle_verified_paddle_subscription` | function | `20261021003500_paddle_atomic_settlement.sql` | yes |
| `settle_verified_paystack_payment` | function | `20261021001500_paystack_atomic_settlement.sql` | yes |
| `staff_hr_sensitive` | function | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | yes |

`comment_attachments` is the one `[AUTO_REPAIR_SAFE]` table.

## The 16 drifted columns (6 tables)

| Table | Column | Defined in | Kind |
| --- | --- | --- | --- |
| `activity_timeline` | `entity_type` | 038_critical_infrastructure.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `address` | 022_business_branding.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `custom_name` | 012_custom_branding.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `custom_tagline` | 012_custom_branding.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `email` | 022_business_branding.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `phone` | 022_business_branding.sql | DEPLOYMENT_DRIFT |
| `business_branding` | `website` | 022_business_branding.sql | DEPLOYMENT_DRIFT |
| `comments` | `entity_type` | 038_critical_infrastructure.sql | DEPLOYMENT_DRIFT |
| `cost_centers` | `code` | 039_operations_backbone.sql | DEPLOYMENT_DRIFT |
| `cost_centers` | `name` | 031_business_infrastructure.sql | DEPLOYMENT_DRIFT |
| `demand_activity` | `action` | 20260903150000_production_contract_reconciliation.sql | DEPLOYMENT_DRIFT |
| `demand_activity` | `details` | 20260903150000_production_contract_reconciliation.sql | DEPLOYMENT_DRIFT |
| `demand_activity` | `entity_id` | 20260903150000_production_contract_reconciliation.sql | DEPLOYMENT_DRIFT |
| `demand_activity` | `entity_type` | 20260903150000_production_contract_reconciliation.sql | DEPLOYMENT_DRIFT |
| `demand_activity` | `lead_id` | 20260903150000_production_contract_reconciliation.sql | DEPLOYMENT_DRIFT |
| `meeting_captures` | `deleted_at` | 20260818500000_meeting_recording_capture_phase_b.sql | DEPLOYMENT_DRIFT |

All `DEPLOYMENT_DRIFT` — a migration defines each, so this is the chain not
having been applied, not broken code. (`SCHEMA_DEFECT` — a frontend column no
migration defines — is **zero**.)

## What this means

Both failing checks are closed by the **same** artefact: the 23-migration
convergence apply set. The set is locally proven to apply clean and be
idempotent (23/23, twice), and it contains no `DROP TABLE`, `DROP COLUMN` or
`TRUNCATE`. See `CONVERGENCE_APPLY_SET_RUNBOOK_2026-10-22.md`.

So the single remaining production blocker is an **authorised apply** of a set
that has been rehearsed. It is not a research problem, an unknown, or a code
defect. It needs `SUPABASE_DB_URL` and owner approval to write to production.

## Limits of this probe

- It is a **read-only** probe using the publishable key. It proves absence and
  signature shape for the probed objects; it cannot read row contents, so it
  cannot certify data correctness (e.g. the settlement-ledger rows).
- 584 of 600 probed columns report `unknown` — the column prober only reaches
  what PostgREST will expose to the publishable key. The 16 confirmed drifts are
  the ones it can see; the true count is at least that.
- It does not and cannot prove that the apply will succeed. It proves the set is
  the right one and is safe to attempt.

## A second, distinct defect found by the probe: merged but not deployed

The contract probe reported `edge_functions_preflight_failed: ["export-business-data"]`
— the function is **DEPLOYED** (the probe sees it, an OPTIONS request reaches it)
yet it fails the browser CORS preflight. Verified directly against live:

```
OPTIONS /functions/v1/export-business-data   -> HTTP/2 405   (no Access-Control-Allow-Origin)
OPTIONS /functions/v1/email-service          -> HTTP/2 200   access-control-allow-origin: *
```

The source is correct. `supabase/functions/export-business-data/index.ts` handles
`OPTIONS` at line 68 (`return new Response(null, { status: 204 })`) and sets
`Access-Control-Allow-Origin` on every response via `getCorsHeaders`.

That fix is **merged into `origin/main`** — commit `5eb2bd50`, "fix(export): CORS
preflight for browser-invoked export + verifier blind spot (#522)", confirmed an
ancestor of `origin/main` via `git merge-base --is-ancestor`.

So this is not a code defect and not a merge gap. It is a **deployment gap**: the
live artifact predates the merge. Consequence: the browser export journey is
unreachable from `app.avenize.com` — a user clicking Export gets an opaque network
error, because the preflight never succeeds. The export RPC being present
(`can_export_business_data`) does not help; the request never gets that far.

This is a **distinct** blocker from the schema drift. Applying the 23-migration set
does **not** fix it. It is cleared only by redeploying the edge function:

```
supabase functions deploy export-business-data --project-ref kgsgqvatyleetyquffya
```

This is exactly the "CL-19/20 export CORS fix merged not deployed" item the owner
flagged, now confirmed still live with direct HTTP evidence. Note also that
`5eb2bd50` says it fixed a *verifier blind spot* — the preflight check that caught
this was itself added by that PR, which is why the failure surfaces now.
