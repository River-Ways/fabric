# AVENIZE DISASTER RECOVERY

**Version:** 1.1 (2026-12-25). This is an operating runbook, not evidence that a
backup, restore or rollback drill has passed. Every recovery claim must be backed
by a dated, reproducible evidence record.

Avenize owns the migration chain, application release and edge-function
deployment. Supabase and Vercel provide platform-level recovery mechanisms whose
availability and retention depend on the current account configuration.

## 1. Backups and recovery evidence

- **Database backups:** Supabase-managed backups and point-in-time recovery may
  be available according to the active Supabase plan and project configuration.
  The current retention window, restore-point availability and downloadable
  backup status must be checked in the Supabase project before assigning an RPO.
  Do not infer a recoverable logical backup from a dashboard backup indicator.
- **Schema-as-code:** `supabase/migrations/` is the authoritative schema history.
  Replaying the migration chain proves that the schema can be reconstructed; it
  does not restore customer rows, storage objects, auth users, secrets or provider
  state.
- **PostgreSQL version:** production is PostgreSQL 17.6. The CI migration service
  has been moved from PostgreSQL 15 to PostgreSQL 17 so the migration replay gate
  exercises the production major version. This remains a schema-replay test, not
  a data-restore drill.
- **Code:** GitHub is the source of truth for code and migration history. Vercel
  deployment history records built application artifacts. Neither replaces a
  database backup.

## 2. Recovery objectives

These are planning targets, not measured service guarantees. Confirm and record
actual results during authorized drills before publishing them as RPO/RTO claims.

| Objective | Planning target | Evidence required |
|---|---|---|
| RPO (data) | Supabase PITR window | Active plan, backup schedule, retention and a restorable point confirmed in Supabase |
| RTO (schema rebuild) | Under 1 hour | Timed PostgreSQL 17 migration replay with per-file report and contract scan |
| RTO (frontend rollback) | Under 10 minutes | Timed Vercel promotion of a known-good deployment plus production smoke checks |
| RTO (edge functions) | Under 15 minutes | Timed redeploy of the recorded prior function version and endpoint verification |

## 3. Restore and rollback procedures

### 3.1 Schema replay (CI)

The CI full-chain migration job uses PostgreSQL 17. A passing run proves that the
migration chain applies to a clean PostgreSQL 17 database under the tested
configuration. It does **not** prove that a production backup can be restored or
that production data is recoverable.

### 3.2 Logical backup and isolated data restore

Before a production migration or other material database change:

1. Use a pinned PostgreSQL 17 client against the verified production project.
2. Create a logical archive outside the repository with restricted permissions.
3. Record the server/client versions, timestamp (UTC), source project reference,
   operator and exact command. Calculate and verify the archive checksum.
4. Inspect the archive with `pg_restore --list`.
5. Restore it with `pg_restore --exit-on-error` into a newly created, isolated,
   disposable PostgreSQL 17 database that cannot connect to production.
6. Validate schemas, tables, indexes, constraints, triggers, function signatures,
   RLS policies/grants, representative critical row counts, large objects,
   sequence state and representative application queries.
7. Run the export-role matrix and cross-tenant denial tests against the restored
   copy. Retain sanitized logs and expected-versus-actual results.

A checksum and table-of-contents listing prove archive integrity checks only; they
do not prove that the archive can be restored. Any unexplained warning, failed
restore or data/schema mismatch means STOP. Never use `--clean` against production.

A Supabase PITR restore, if supported by the active plan, must target a new
isolated project first. Verify the restored data and application behavior there.
Do not repoint production environment variables or promote a restored project
without explicit owner approval.

### 3.3 Frontend rollback

1. Record the currently serving production deployment and its commit SHA before
   every release.
2. Keep the last known-good READY production deployment identifiable in Vercel.
3. If the new application release is unhealthy, promote the last known-good
   deployment using the Vercel deployment controls.
4. Verify the custom domains, TLS, public routes, login, session persistence,
   consent behavior and critical business journeys after promotion.
5. Record the triggering deployment, rollback target, operator, timestamps and
   smoke-test evidence.

Vercel deployment history exposes rollback candidates, but that is not proof that
a rollback has been rehearsed. A frontend rollback does not reverse database
migrations or restore deleted customer data.

### 3.4 Edge-function rollback

Record the exact deployed function source commit and the prior known-good source
for every production function release. If a function release is unhealthy, restore
the prior source from Git, redeploy only the affected function after review, and
verify its authentication, authorization, request contract and downstream effects.
Do not assume that redeploying an older function reverses database changes.

## 4. Migration recovery

- Prefer forward fixes with a new migration. Do not hand-edit production schema.
- Migrations must be replay-safe and idempotent where required by the migration
  contract.
- A failed apply must retain its per-file result. Do not assume a transaction
  rolled back if the apply result is indeterminate; inspect the live state first.
- Database rollback is not equivalent to frontend rollback. Use a tested reverse
  migration only when one exists and its effects are understood; otherwise use a
  forward correction or a verified isolated restore under an approved recovery
  plan.
- Never run production DDL until the PostgreSQL 17 backup has been restored and
  validated in an isolated target.

## 5. Data corruption response

- Prefer reversible business actions: preserve originals and record undo/void/
  correct/amend operations with actor, timestamp, reason and snapshot.
- Use audit records to scope affected rows and identify writes that lack expected
  audit evidence.
- Preserve a copy of relevant logs and evidence before attempting repair.
- Do not auto-repair financial, entitlement or authorization state without
  explicit rules and an auditable owner-approved procedure.

## 6. Service outage behavior

The following are intended degraded-mode behaviors; each still requires an
operational exercise:

- **Supabase unavailable:** show the offline/degraded state; never fake a write.
- **Vercel unavailable:** communicate the outage through the independent
  operations/status channel; confirm whether Supabase APIs remain reachable.
- **Paystack unavailable:** fail checkout honestly; do not mark payment successful
  or activate entitlements without provider verification.
- **Resend unavailable:** retain queued email events and drain them after recovery;
  do not report queued messages as delivered.
- **Edge Function unavailable:** surface a bounded, honest failure; do not silently
  bypass server-side authorization or perform the operation from the browser.

## 7. Current open evidence

As of 2026-12-25:

- PostgreSQL 17 migration replay is being added to the CI gate; its exact-head
  result must pass before this runbook can claim schema replay certification.
- No PostgreSQL 17.6 production backup has been evidenced as restored into an
  isolated target in this closeout.
- Supabase backup/PITR retention and actual RPO are not independently verified.
- Vercel has READY production history and rollback candidates, but no live
  rollback rehearsal has been recorded.
- Edge-function rollback and degraded-mode exercises remain unverified.

## 8. Never do

- Never restore by hand-editing production data outside an approved migration.
- Never run a restore against production as a test.
- Never equate a migration replay, archive checksum or dashboard backup indicator
  with a successful data restore.
- Never claim recovery complete without the relevant smoke gate and retained
  evidence.
- Never promote, roll back, repoint production environment variables or alter
  production DNS without the required owner authorization.
