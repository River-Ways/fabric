# The reviewed convergence plan does not converge production

Date: 2026-10-23
Candidate: `e8c5ac3` (`integrate/cl12-into-610`)
Status: **NO-GO confirmed, with a stronger reason than the owner gave.** Production
freeze held throughout: every production statement in this investigation was
`SELECT`, `information_schema`, or `pg_dump --schema-only`. Zero writes.

## Headline

The owner's item 2 (payment settlement still a release blocker) is correct, and the
cause is worse than "not yet applied": **applying the approved plan halts on its
second file**, so the three payment settlement functions are never reached.

    APPROVED set, real apply semantics (ON_ERROR_STOP=1 --single-transaction, halt on first failure)
      1. 20260824200000_meeting_lifecycle_compliance.sql            OK
      2. 20260914190000_harden_mass_assignment_column_privileges.sql FAIL
         ERROR: column "code" of relation "teams" does not exist
      HALTED after 1/31 migrations.

Positions 9 and 10 of that set are `20261021001500_paystack_atomic_settlement.sql` and
`20261021003500_paddle_atomic_settlement.sql`. They are behind the halt, so they do not
land. Measured after the halted run: `settle_verified_paystack_payment` count = **0**.

## Method

Replica built from production itself, read-only, then the plan applied to it:

    pg_dump "$SUPABASE_DB_URL" --schema-only --no-owner --no-privileges \
        --schema=public --schema=auth --schema=storage > prod_schema.sql
    # restore into postgres:15, apply the plan with the real script's psql semantics

The replica reproduces production's drift exactly for the objects under test — the
three payment functions ABSENT, both trigger controls ABSENT, `teams` without `code`.
(One known infidelity: the replica lacks `invites`, which production has. That single
case is treated as an artifact and excluded from the findings below.)

## Finding 1 — 18 of the 58 reviewed migrations abort on production's schema

    APPLIED=40 FAILED=18   (stable across re-runs)

Causes, verified by direct `information_schema` query against **production**, not the
replica. `0` = column genuinely absent on production, so the abort is real:

| Migration | Missing object | On production |
|---|---|---|
| 023_company_home_blocks.sql | performance_reviews.business_id | 0 |
| 031_business_infrastructure.sql | assets.branch_id | 0 |
| 032_fix_plan_pricing.sql | staff_benefits.staff_id | 0 |
| 037_analytics_events_system.sql | user_activity_daily.activity_date | 0 |
| 038_critical_infrastructure.sql | documents.metadata | 0 |
| 039_operations_backbone.sql | staff_assignments.department_id | 0 |
| 040_payments_email_whatsapp.sql | emails.template_id | 0 |
| 054_maintenance_unification.sql | maintenance_records.completed_date | 0 |
| 060_context_graph_ontology_trust.sql | claims.actual_outcome | 0 |
| 109_event_catalog_completion_and_repairs.sql | inventory.quantity | 0 |
| 20260818500000_meeting_recording_capture_phase_b.sql | meeting_captures.creator_id | 0 |
| 20260914190000_harden_mass_assignment_column_privileges.sql | teams.code | 0 |
| 998_create_all_missing_tables.sql | inventory.category_id | 0 |
| zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql | teams.code | 0 |
| zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql | staff.functional_role_id | 0 |
| zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql | approvals.approval_id | 0 |
| 20261008200000_shadowed_schema_column_repair.sql | (trigger references lifecycle_configuration) | see note |
| 999_security_fixes.sql | relation invites | **1 — replica artifact, excluded** |

The class is the one already documented for `998` and `business_events`: production's
tables were hand-built to an older shape, `CREATE TABLE IF NOT EXISTS` is a silent
no-op, and a later statement in the same file references a column that was therefore
never added. `023` is the clearest case — production's `performance_reviews` has 7
columns (`id, staff_id, review_period, rating_overall, strengths, improvements,
created_at`); the chain defines 36.

## Finding 2 — the documented rehearsal does not model production

`scripts/rehearse_convergence_from_live.sh` recreates drift on a **full-chain** database,
then applies the plan. On a full-chain database the modern table shapes are present, so
17 of these 18 aborts cannot occur. Run as documented it reports "applied 58 migrations
from the reviewed set" with a single unrelated failure (`038`).

That is not a rehearsal of production. A plan that converges a database built by the
chain is not evidence about a database that was not. The rehearsal needs to start from
production's actual schema, which is what this investigation did.

## Finding 3 — the contract/closure gates pass while production is not converged

The function privilege closure reports `verified` on a full chain, and the contract
manifest covers all 18 application-required functions. Neither is evidence about
production. Measured on production: the three payment settlement functions are ABSENT
and the two trigger controls are ABSENT. A green local count is not a release signal —
which is the owner's point, now with a concrete instance.

## Finding 4 — triggers remain outside the plan

Confirmed again: `convergence_plan.json` has no trigger kind. Applying the plan leaves
`enforce_subscription_checkout_rate_limit` and `reject_goods_receipt_mutation` ABSENT,
because their defining migrations (`20260914195000`, `20261020183000`) are outside the
set. On the full chain both exist and are correctly attached — so the chain is not the
problem; the plan's coverage is.

## Finding 5 — CI produced no evidence on this candidate

Two independent reasons, both verified:

1. `ci.yml` triggers on push to `main`/`develop`/`fix/continuous-operationalization-*`
   and on pull requests to `main`. The candidate is on `integrate/cl12-into-610` with
   no PR. GitHub API: **0 workflow runs** for SHA `e8c5ac33`.
2. The runner outage is still active — recent runs on other branches show
   `runner_id=0`, `steps=0`, i.e. failure before runner allocation.

So "CI ran on the final SHA" is **false**, and no CI claim in the previous session's
report should be relied on for this candidate.

## Not a finding — RLS coverage is complete

RLS-enabled tables track the table count exactly: production 537/537, replica 533/533.
An earlier apparent drop (548 -> 541) was the replica's extra tables being replaced,
not lost RLS. Recorded so it is not re-raised as a regression.

## Correction to the previous session's report

The claim "convergence guards 33 passed / 9 failed — identical to the pre-change
baseline" stands. The claim that the plan is applicable does not. The previous session
verified the plan against a **full chain**, where it does converge. It never verified
it against **production's schema**, where it does not. That gap is the substance of
this document.

## What is required before this can be a release candidate

1. Repair the 17 real aborts additively — each needs the missing column added, or the
   referencing statement guarded, in the same file that fails. Do not widen the plan to
   route around them.
2. Re-run the rehearsal **from production's schema** and require 0 aborts, with the
   three payment functions PRESENT and correctly privileged afterwards.
3. Add a trigger kind to the plan and verifier, and decide explicitly whether the two
   absent controls are restored.
4. Re-approve the plan as a scope change (58 entries, 30 migrations different from the
   approved 31), then get CI to run on the candidate — which requires either a PR to
   `main` or an added trigger, and the runner outage to be resolved.
