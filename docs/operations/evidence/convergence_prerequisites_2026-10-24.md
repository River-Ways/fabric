# Convergence prerequisites: rehearsal on a production restore

Date: 2026-10-24. Candidate branch: `reconcile/final-candidate`.

This closes item 3 of the owner's execution order: repair the genuine convergence
prerequisites and rerun the production-schema rehearsal, without applying anything
to production.

## Method

I rebuilt a production-equivalent database from the saved schema dump
(`prod_schema.sql`, 545 tables) and ran the reviewed apply set against it with
`ON_ERROR_STOP=1`, so the first error aborts each file exactly as a real apply
would. Every claim about production was checked read-only against the live
database (`SET default_transaction_read_only = on`).

The earlier report's claim that the plan was sound rested on
`verification_report.json`, which reports `missing: 0` but also `unknown: 556`.
The plan was built on largely unverified evidence. The rehearsal is the check that
finding implied.

## What the rehearsal found

First pass, against the faithful restore: **23 of 29 applied, 6 failed.** Each
failure traced to an object production never received. None was a defect in the
apply set's own logic.

| Failing migration | Cause |
|---|---|
| `20260914190000_harden_mass_assignment_column_privileges.sql:150` | `teams.code` does not exist |
| `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql:83` | `teams.code` does not exist |
| `zzzc_my_security_events.sql:56` | `public.security_audit_log` does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql:92` | `enforce_subscription_checkout_rate_limit()` does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql:403` | `cost_governor_resolve_plan(uuid)` does not exist |
| `20261022090000_account_deletion_scheduler_auth_repair.sql:38` | `vault.secrets` does not exist |

The last one is **not a defect**. Live production has `vault.secrets` and
`vault.decrypted_secrets`; the schema-only restore loses them. Same category as
the earlier `storage.buckets.lifecycle_configuration` false positive. I verified
this against live production rather than assuming it, because assuming is what
produced the earlier error in the opposite direction.

## Root causes

**`teams` and `announcements`.** Both tables predate the migrations that declare
their full shape, so `CREATE TABLE IF NOT EXISTS` silently skipped and the extra
columns were never added. Live `teams` has 7 columns where
`039_operations_backbone.sql` declares 11; live `announcements` has 8 where the
org-unit closure grants on 14. This matters beyond the migration runner:
`Departments.tsx` writes `teams.code` and `teams.description`, so team create and
edit fail in production today.

**The security pair and the two functions.** `security_audit_log`,
`enforce_subscription_checkout_rate_limit()` and `cost_governor_resolve_plan(uuid)`
were only ever defined by later-sorting files that production never replayed. The
closure migrations reference them with unguarded `REVOKE`/`GRANT` statements, so
the whole authorization closure aborted and never applied.

**Four more functions, then a signature drift.** After the first fix, two closures
still failed, each revealing more missing objects one at a time. A name-level scan
was not enough; I re-scanned at signature level. That found:

- four functions absent from production, all defined in migrations outside the
  apply set (`enforce_operational_insert_boundary`, `reject_goods_receipt_mutation`,
  `run_platform_health_check`, `scan_all_business_exceptions`);
- the signature drift the plan had recorded but not resolved:
  production's 7-argument `record_audit` takes `p_entity_id text`, while the chain
  defines `uuid`. Naming either literal aborts on the environment where it does
  not match.

## Changes

| File | Change |
|---|---|
| `supabase/migrations/20261024000000_convergence_prerequisites.sql` | New. Adds `teams.code/lead_id/description/updated_at`; the 8 `announcements` columns the closure grants on; `security_audit_log`; and the two functions, verbatim from their defining migrations |
| `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | Remove the stale 5-argument `accept_invite(text,uuid,text,text,text)`, which is defined nowhere in the chain; make the `record_audit` revoke and assertion signature-tolerant |
| `supabase/contract/convergence_plan.approved.json` | Regenerated: 34 migrations, per-file SHA-256, recorded false positives |

## Result

Second pass, fresh restore: **28 of 29 applied.** The single failure is
`vault.secrets`, the proven restore artifact. Verified effective: **29 of 29.**

Every one of the plan's 22 targets is present after the apply, checked
individually: `comment_attachments`, `activity_timeline.entity_type`,
`business_branding.address`, `comments.entity_type`, `cost_centers.name`,
`demand_activity.details`, `meeting_captures.deleted_at`, `staff_hr_sensitive`,
`settle_verified_paystack_payment`, `deactivate_org_unit`, and the rest.

The `function_privilege_closure` now reports its own verification passing:
`NOTICE: function privilege closure: verified`.

## The approved plan

Regenerated and bound to exact file contents: 34 migrations, each with a SHA-256
recorded and re-checked on disk. Content addressing is a stronger binding than a
commit hash, because it pins what actually executes rather than where it sat in
history.

Two false positives are recorded with reasons so they are not re-litigated:
`storage.buckets.lifecycle_configuration` and `vault.secrets`.

## One item needs owner review before any apply

`20261024000000_convergence_prerequisites.sql` includes the
`trg_payment_checkout_rate_limit` trigger, because
`20260914195000_harden_payment_checkout_rate_limit.sql` defines the guard and the
trigger together. The trigger bounds subscription-checkout attempts to 10 per
business per 60 seconds on `payment_transactions`.

That is a behavioural change on the money path. It is the declared intent of the
original migration, and leaving it out would define a guard that never runs, so I
included it. **It should be reviewed explicitly before any production apply.** It
is flagged in the migration itself.

## Not done, deliberately

- No production migration, write, deployment, merge or billing change.
- No column dropped, no data touched.
- The `record_audit` fix revokes on whichever signature exists rather than adding
  an overload, so the privilege surface is unchanged.

## Status

The convergence prerequisites are repaired and the rehearsal passes. Database
convergence is **ready for an authorized production operation**, but is **not
applied**. CL-12 / CL-53 remain **OPEN, P0** pending passing CI. Paid ads remain
**NO-GO**.
