# Live production convergence — evidence and safe next steps

**Current decision: ADS NO-GO.** This page records live database drift; it is not a release certification.

> **Safety gate:** Do not run `apply_migrations_live.sh` or any production DDL from this page until the PostgreSQL 17 backup-and-restore requirements in [the production DB convergence runbook](./PRODUCTION_DB_CONVERGENCE_RUNBOOK.md) are satisfied and the release owner approves the apply window. The prior PostgreSQL 15 rehearsal is not sufficient evidence for the production PostgreSQL 17.6 server.

## Live read-only findings (2026-10-17)

Read-only SQL was executed against the connected production Supabase project. No DDL, DML, migration, payment, or deployment was performed.

- Production server: PostgreSQL **17.6**.
- All **16** columns listed below were queried and are **MISSING**.
- All **8** objects listed below were queried and are **MISSING**.
- `save_meeting_decision` has the stale three-argument signature; the expected four-argument `(uuid, text, text, text)` signature is absent.
- These findings establish schema drift, not that applying migrations is currently safe.

## The 8 missing objects

| Object | Kind | Defined in |
|---|---|---|
| `comment_attachments` | table | `20261008200000_shadowed_schema_column_repair.sql` |
| `can_export_business_data` | function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| `demand_funnel` | table | `zzzaaa_demand_capture.sql` |
| `my_security_events` | table | `zzzc_my_security_events.sql` |
| `reconcile_email_campaign` | function | `20261010100000_email_events_processing_claim.sql` |
| `record_announcement_view` | function | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| `record_business_capture` | function | `zzzzzz_capture_emitter.sql` |
| `staff_hr_sensitive` | function | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |

The three authorization closures `can_export_business_data`, `staff_hr_sensitive`, and `my_security_events` must be reviewed and applied together with their guarded capabilities. Do not create partial access-control state by manually adding individual objects.

## Signature drift

| Function | Live signature | Expected signature |
|---|---|---|
| `save_meeting_decision` | `(p_meeting_id, p_decision_text, p_rationale)` | `(p_meeting_id, p_decision_text, p_rationale, p_status)` |
| `transition_demand` | `(p_entity_id, p_entity_type, p_new_status)` | `(p_entity, p_entity_id, p_to_status, p_lost_reason)` |

The three-argument `save_meeting_decision` overload can make named-argument calls ambiguous when the four-argument overload is introduced. The reviewed closure migration is intended to remove the stale overload after the canonical function is installed. Verify the actual signatures after any approved apply; do not assume this is resolved from a migration file alone.

## The 16 missing columns

| Table | Missing columns |
|---|---|
| `activity_timeline` | `entity_type` |
| `business_branding` | `address`, `custom_name`, `custom_tagline`, `email`, `phone`, `website` |
| `comments` | `entity_type` |
| `cost_centers` | `code`, `name` |
| `demand_activity` | `action`, `details`, `entity_id`, `entity_type`, `lead_id` |
| `meeting_captures` | `deleted_at` |

The documented root cause is migration shadowing: an earlier migration created tables before a later `CREATE TABLE IF NOT EXISTS` declaration, so replaying that declaration does not add the canonical columns. Use the approved convergence plan and targeted repair migrations; do not regenerate historical migration files or blindly replay the chain.

## Mandatory release sequence

1. Create a restricted PostgreSQL 17 logical backup outside the repository; verify checksum and archive TOC.
2. Restore it into a disposable isolated PostgreSQL 17 database and retain logs/version evidence.
3. Deep-validate schema, indexes, constraints, triggers, function signatures, representative data, large objects, extensions, and sequence state. Document separate recovery for Supabase Auth, Storage, Edge Functions, project configuration, and secrets.
4. Validate the approved migration manifest and each migration SHA-256. Reconcile any prior partial-apply state against live facts.
5. Run export-authorization and cross-tenant regression tests on the isolated restored copy; obtain explicit human release-owner approval.
6. Only then apply the reviewed migration set, using the guarded apply procedure; immediately run `scripts/verify_live_db.sh` and `APP_URL=https://app.avenize.com bash scripts/verify-production.sh`.
7. Verify the actual Cloudflare-served commit and critical browser journeys. Separately verify Google OAuth, a controlled Paystack transaction lifecycle (provider result → webhook/ledger → active entitlement → attribution), and successful executable CI evidence.
8. Run `npm run avenize:ads-readiness`. A schema pass alone is not ads readiness.

## Current terminal status

- Database schema convergence: **BLOCKED** — drift confirmed; no qualifying PostgreSQL 17 backup/restore evidence available here.
- Production migration: **NOT RUN** — no production writes made.
- Production OAuth and payment lifecycle: **NOT VERIFIED**.
- Executable CI and ads-readiness gate: **NOT RUN / BLOCKED** from this connection; failed GitHub Actions job summaries with no step logs are not test evidence.
- Ads: **NO-GO** until every critical gate has evidence-backed terminal status.

The live DB findings above were collected read-only on 2026-10-17. Re-run the checks after any approved migration and update this document with actual output; never turn expected results into claimed results.
