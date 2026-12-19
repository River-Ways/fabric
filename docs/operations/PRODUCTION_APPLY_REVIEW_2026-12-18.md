# Production apply review — public lead intake

**Status:** proposed, **not approved, not applied**. Nothing here has been run
against the production database except read-only queries.

**Scope:** `20261218120000_public_lead_intake.sql`,
`20261218130000_marketing_lead_source_breakdown.sql`,
`zzzzzzzzzzzzzzzzzzzzzzzzzz_public_form_rate_limit_lockdown.sql`.

The owner's premise is correct: `scripts/apply_migrations_live.sh` applies
**every** migration in the repository, not one file. This document exists so the
decision can be made against measured facts.

---

## 1. What is proposed, exactly

| File | Adds | Destructive? |
|---|---|---|
| `20261218120000_public_lead_intake.sql` | `platform_lead_routing`, `marketing_consent_events`, `submit_public_lead()`, `platform_marketing_leads()`, `consume_public_form_rate_limit()`; `ADD COLUMN IF NOT EXISTS` on `leads` | No drops, no data change |
| `20261218130000_marketing_lead_source_breakdown.sql` | `platform_admin_lead_source_breakdown(int)` — **already exists live**, reproduced with identical behaviour | No |
| `zzzzzzzzzzzzzzzzzzzzzzzzzz_public_form_rate_limit_lockdown.sql` | Revokes the limiter from client roles | No |

The only statement touching an existing table is `ADD COLUMN IF NOT EXISTS` on
`leads`: it cannot fail on an existing column and cannot lose data.

## 2. What the live script would apply, and why it is the wrong vehicle

`apply_migrations_live.sh` runs all **471** files in filename order, twice. It is
not transactional, does not stop on error, and reports per file. Against a
hand-managed live database that is 471 chances to meet an object whose live shape
differs from the repository's assumption.

Measured live (read-only, `SUPABASE_DB_URL`):

- contract objects in the repository: **1210**
- objects absent live: **124** (45 tables, 1 view, 77 functions, 1 bucket)
- functions present under a different signature: **0**
- migrations with at least one absent object: **43**

A full-chain apply would attempt 43 migrations' worth of reconciliation, not one
file's worth. That is the risk being declined, correctly.

### Pending migrations, by number of absent objects

```
migrations with at least one missing object: 43
   10  023_company_home_blocks.sql
    1  029_beta_testing_infrastructure.sql
    2  031_business_infrastructure.sql
    1  032_fix_plan_pricing.sql
    5  037_analytics_events_system.sql
    4  038_critical_infrastructure.sql
   16  039_operations_backbone.sql
    7  040_payments_email_whatsapp.sql
    3  045_purchase_vendor_workflow.sql
    1  046_missing_table_backfill.sql
    1  054_maintenance_unification.sql
    1  060_context_graph_ontology_trust.sql
    6  109_event_catalog_completion_and_repairs.sql
    1  20260101000007_usage_telemetry.sql
    2  20260818500000_meeting_recording_capture_phase_b.sql
    9  20260824170000_cost_governor.sql
    1  20260909235950_thick_core_transaction_integrity.sql
    2  20260914190000_harden_mass_assignment_column_privileges.sql
    1  20260914192000_harden_insert_system_fields_v1.sql
    1  20260914195000_harden_payment_checkout_rate_limit.sql
    3  20260917090000_account_deletion_requests.sql
    1  20260921100000_pg_cron_platform_health_check.sql
    4  20261008200000_shadowed_schema_column_repair.sql
    1  20261008210000_reporting_manager_tenant_guard.sql
    1  20261008213000_observer_exception_scan_schedule.sql
    1  20261014152000_platform_error_ingest_reconciliation.sql
    2  20261117210000_sarah_atomic_daily_quota.sql
    5  20261218120000_public_lead_intake.sql
    2  998_create_all_missing_tables.sql
    4  999_security_fixes.sql
    6  zz_rpc_role_authorization_closure.sql
    1  zzz_auth_protocol_repair.sql
    1  zzzaaa_demand_capture.sql
    1  zzzzzz_capture_emitter.sql
    1  zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql
    1  zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql
    2  zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql
    2  zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql
    4  zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql
    2  zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql
    2  zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql
    1  zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql
    1  zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql
```

Method: `production_contract.json` supplies the canonical object list and the
file defining each object; the live catalog is queried for each. A file appears
when at least one object it defines is absent live. This measures *absent
objects*, not *unapplied files* — a partially applied file appears too.

### Recommendation

Apply the three files directly, in order, instead of running the live script:

```bash
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261218120000_public_lead_intake.sql
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261218130000_marketing_lead_source_breakdown.sql
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_public_form_rate_limit_lockdown.sql
```

Each is idempotent and was re-applied twice on a full-chain database. The other
121 absent objects stay absent, exactly as today, until a separate reconciliation
is approved.

## 3. Authorization evidence

Measured on a full-chain postgres:15 database:

| Role | submit_public_lead | platform_marketing_leads | rate limiter | leads INSERT | routing SELECT | consent SELECT |
|---|---|---|---|---|---|---|
| `anon` | **yes** | no | no | **no** | no | no |
| `authenticated` | yes | yes (gated) | no | yes | no | yes |
| `service_role` | yes | yes (gated) | yes | yes | no | yes |

- `platform_marketing_leads()` is gated by `is_platform_admin()` and returns zero
  rows for everyone else; `anon` cannot execute it at all.
- `consume_public_form_rate_limit()` is revoked from `PUBLIC`, `anon` and
  `authenticated`; only the owner and `service_role` hold EXECUTE.
- `anon` cannot INSERT into `leads`; the old `leads_public_insert` policy is
  dropped and the revoke re-asserted in a `zz…` closure, because
  `998_create_all_missing_tables.sql` sorts after every dated migration and
  re-grants broadly.
- A caller-supplied `business_id` is ignored; the destination comes from
  `platform_lead_routing` only.

Asserted, not described: `tests/database/30_public_lead_intake.sql` (40
assertions on the full chain) includes this matrix and a negative control for
each denial.

## 4. Ops Console restriction

- `/riverways-admin` renders nothing for a non-operator: the page calls
  `isRiverwaysAdmin()` first and shows a restricted screen otherwise.
- The Marketing Leads tab reads through `platform_marketing_leads()` — never
  `leads`, never `marketing_consent_events` — so the server gate holds even if an
  operator edits the client.
- With the destination empty (the approved default) every enquiry is unrouted and
  appears only there. A routed enquiry does not appear there; asserted.

## 5. The two undocumented live objects

| Object | Shape | Data | Authorization | Assessment |
|---|---|---|---|---|
| `company_leads` | `id, business_id, name, email, message, created_at` | 0 rows | RLS on, 4 tenant-scoped policies, 1 FK | An earlier draft of the lead table; nothing in the repository references it. **Recommend retire** — dropping it is a separate, explicitly approved change, and it is not dropped here. |
| `platform_admin_lead_source_breakdown(int)` | returns `(source, leads, businesses, qualified, won)` | reads `leads` | `is_platform_admin()` inside the query; EXECUTE to `service_role` only | A useful marketing metric built directly in production. **Adopted** as `20261218130000…` with identical behaviour so a replay can recreate it and a gate can see it. |

## 6. Client IP addresses — correction and assessment

Describing MD5-hashed addresses as "anonymized" was wrong and is removed. A
digest of an IPv4 address is **pseudonymous**: the space is ~4.3 billion, so the
digest is reversible by enumeration by anyone holding it. Three changes follow:

1. **The pseudonym is no longer written onto the lead record.** It previously
   travelled into `leads.metadata`, which would have carried it into a tenant
   workspace and any export. It is now confined to the limiter's counter row.
2. **Retention is bounded.** The limiter deletes counter rows whose window has
   passed (older than one day), so `auth_rate_limits` is not a long-term visitor
   log. Asserted in the suite.
3. **Keyed hashing when a key exists.** With `app.settings.ip_hash_key`
   configured the digest is HMAC-SHA256; without it MD5 remains as a fallback so
   the limiter still works.

Residual risk, stated plainly: without a configured key, an operator with
database access can confirm whether a given address submitted recently, inside
the one-day window. Access is restricted (`auth_rate_limits` is RLS-deny-all; the
limiter is revoked from client roles) and the row carries no name, email or
content — but it is still personal data.

Options, in order of preference:

- set `app.settings.ip_hash_key` to a random value held outside the database, so
  a leaked digest cannot be enumerated without the key;
- or drop the IP counter and rely on the per-email limit plus edge rate
  limiting, accepting weaker protection against one source rotating addresses.

## 7. Backup and recovery

Before applying:

1. Confirm the Supabase backup / PITR state for the project in the dashboard
   (not readable from SQL).
2. Snapshot the objects in scope:

```bash
pg_dump "$SUPABASE_DB_URL" --schema=public \
  --table=public.leads --table=public.auth_rate_limits \
  -f pre_lead_intake_$(date +%Y%m%dT%H%M).sql
```

Rollback, if the apply must be undone (all objects are additive):

```sql
drop function if exists public.submit_public_lead(jsonb);
drop function if exists public.platform_marketing_leads(integer, integer);
drop function if exists public.consume_public_form_rate_limit(text, text, integer, integer, integer);
drop table if exists public.marketing_consent_events;
drop table if exists public.platform_lead_routing;
```

Rolling back loses enquiries captured in the meantime: a first-hours action, not
a routine one.

## 8. Post-apply smoke test

```sql
-- 1. objects exist
select to_regclass('public.platform_lead_routing') is not null as routing,
       to_regprocedure('public.submit_public_lead(jsonb)') is not null as submit,
       to_regprocedure('public.platform_marketing_leads(integer,integer)') is not null as inbox;

-- 2. intake open and unrouted (the approved default)
select accepts_leads, destination_business_id is null as unrouted
  from public.platform_lead_routing where id = 'marketing';

-- 3. the anonymous path cannot write the table or read the inbox
select has_table_privilege('anon','public.leads','INSERT') as anon_can_insert,            -- expect f
       has_function_privilege('anon','public.platform_marketing_leads(integer,integer)','EXECUTE') as anon_can_read_inbox;  -- expect f

-- 4. a real submission, then its removal
select public.submit_public_lead('{"full_name":"Smoke Test","email":"smoke-test@avenize.com","message":"post-apply check"}'::jsonb);
select count(*) from public.leads where email = 'smoke-test@avenize.com';   -- expect 1
delete from public.leads where email = 'smoke-test@avenize.com';
```

Then in the browser: submit the public form at `https://app.avenize.com/leads`,
confirm the success state, and confirm the enquiry appears in Ops Console →
Marketing Leads.

## 9. What this does not prove

- That the other 121 absent objects are safe to apply. Out of scope; unapplied.
- That the browser path is healthy for real visitors. The form is verified at the
  database and unit-test level; a production browser check needs it live.
- That the consent wording is legally sufficient. It is recorded with a version so
  a later review can identify which text a person agreed to.

## 10. Reproduce this

```bash
# pending-object comparison (read-only)
python3 scripts/verify_production_contract.py        # object level; needs SUPABASE_URL/KEY
psql "$SUPABASE_DB_URL" -tAc "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'"

# authorization matrix (any full-chain database)
psql "$DB" -f tests/database/30_public_lead_intake.sql
```
