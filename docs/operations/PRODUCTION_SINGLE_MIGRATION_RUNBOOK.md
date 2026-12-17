# Production single-migration runbook — Customer One transactional email repair

**Status: NOT APPLIED. Requires independent review and explicit owner authorisation.**

Migration: `supabase/migrations/20261217120000_customer_one_transactional_email_repair.sql`

---

## 0. Why a single-migration procedure exists at all

Production and the repository do not share a migration history:

| Measure | Value |
| --- | --- |
| Repo migration files | 470 |
| Production `supabase_migrations.schema_migrations` rows | 495 |
| Repo files recorded in production by name | **29** |
| Repo files not recorded | **441** |
| Production rows with no repo file | **432** (legacy `fabric_*`, `m001_*`, `p0_*`) |

Two consequences, both decisive:

1. **`scripts/apply_migrations_live.sh` must not be run against production.** It
   loops `supabase/migrations/*.sql` with no history check and no skip logic
   (`for f in $(ls ... | sort)` → `psql -f`). On production it would replay 470
   files over a schema that differs from a fresh chain. It is correct for a
   scratch database and unsafe for production.
2. **`CREATE TABLE IF NOT EXISTS` is not a schema assertion.** It silently
   preserves a different pre-existing shape — which is exactly how
   `email_events.user_id` never landed while every gate reported the table
   healthy.

Therefore: apply **one reviewed file**, record it in history, verify it.

---

## 1. What the file does (and why it is safe to apply in isolation)

Additive and idempotent. Verified by applying it twice on the live schema shape
and on a fresh `postgres:15` chain (470/470).

1. `email_events.user_id` + `email_events_queued_status_idx`
2. Seeds 6 transactional templates (`welcome`, `invite`, `payment_receipt`,
   `payment_failed`, `subscription_changed`, `notification`) with
   `ON CONFLICT (key) DO NOTHING`
3. `queue_email()` — a missing template is recorded as a visible `failed` row
   instead of returning `NULL` silently
4. Fan-out reads the Vault cron secret when the service-key GUC is absent
5. `queue_invitation_email()` trigger — sends on invite insert, skips
   already-expired invites, suppresses a duplicate send for a live invite
6. `email_pipeline_health()` — operator-gated, reports which link is broken

**Transaction safety:** no `CONCURRENTLY`, no `VACUUM`, no explicit
`BEGIN/COMMIT`. The whole file runs inside one transaction.

**No destructive statement:** no `DROP TABLE`, no `DROP COLUMN`, no data
rewrite. Nothing is deleted.

---

## 2. Preflight (read-only)

```sql
-- 2.1 the defect must be present, or there is nothing to repair
select count(*) as email_events_rows from public.email_events;
select count(*) as has_user_id from information_schema.columns
 where table_schema='public' and table_name='email_events' and column_name='user_id';
-- expect: rows = 0, has_user_id = 0

-- 2.2 the writer must be present and broken in the same way
select pg_get_functiondef('public.queue_email(uuid,text,text,jsonb,uuid)'::regprocedure) like '%user_id%';

-- 2.3 baseline for the record
select count(*) from public.transactional_email_templates;
select count(*) from public.invites;
```

Also confirm, outside SQL:

- [ ] A restorable backup / PITR window covers the change.
- [ ] An approved change window and an authorising owner.
- [ ] No other in-flight change touches `email_events`, `invites` or
      `transactional_email_templates`.
- [ ] This file has had the independent review in §8 recorded.

---

## 3. Apply — one file, one transaction

```bash
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction \
  -f supabase/migrations/20261217120000_customer_one_transactional_email_repair.sql
```

`--single-transaction` is required: a failure at any statement rolls back the
entire file, so there is no partially-applied schema to reason about.

---

## 4. Record it in migration history (prevents replay)

Without this row, a future filename-based runner sees the file as pending and
applies it again.

```sql
insert into supabase_migrations.schema_migrations (version, name, created_by)
select '20261217120000',
       '20261217120000_customer_one_transactional_email_repair',
       'manual:customer-one-email-repair'
where not exists (
  select 1 from supabase_migrations.schema_migrations
   where version = '20261217120000'
      or name   = '20261217120000_customer_one_transactional_email_repair'
);
```

**Why `version` is the filename prefix and not an apply-time timestamp:**
existing production rows use an apply-time timestamp in `version` with the
filename stem in `name` (e.g. `version=20261203110734`,
`name=20261203120000_beta_feedback_insert_policy`). A filename-based runner
compares `version` against the file's numeric prefix, so this row deliberately
uses the prefix. That is the only value that makes the runner skip the file.

Verify exactly one row:

```sql
select version, name, created_by
  from supabase_migrations.schema_migrations
 where version = '20261217120000';
```

---

## 5. Post-apply verification

```sql
-- 5.1 column landed
select count(*) = 1 as user_id_present from information_schema.columns
 where table_schema='public' and table_name='email_events' and column_name='user_id';

-- 5.2 templates seeded (expect 6)
select count(*) as templates from public.transactional_email_templates
 where key in ('welcome','invite','payment_receipt','payment_failed',
               'subscription_changed','notification');

-- 5.3 functions present
select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public'
   and proname in ('queue_email','queue_invitation_email','email_pipeline_health','fanout_email_event')
 order by 1;

-- 5.4 the trigger is attached
select tgname from pg_trigger where tgrelid='public.invites'::regclass and not tgisinternal;

-- 5.5 health reports the remaining (non-code) gaps honestly
select public.email_pipeline_health();
```

`email_pipeline_health()` is expected to still report the drain as not-ready
until §7 is complete. That is correct behaviour, not a failure of this step.

**Idempotency proof (optional, safe):** re-run §3. It must exit 0 and §5 must
return the same values.

---

## 6. Failure and recovery

| Situation | Action |
| --- | --- |
| psql exits non-zero | `--single-transaction` already rolled back. Nothing landed. Confirm with §5.1 = 0, fix the cause, re-run §3. |
| Applied without `--single-transaction` and it failed midway | The file is idempotent; re-run §3 in a single transaction. |
| Applied successfully but the history row is missing | Run §4. The schema is already correct; only the record is absent. |
| Applied twice | Harmless: every statement is `IF NOT EXISTS` / `CREATE OR REPLACE` / `ON CONFLICT DO NOTHING`. |
| Rollback genuinely required | All changes are additive. Leave the column and templates in place and disable the triggers (`alter table public.invites disable trigger ...`) — there is no data to restore. A `DROP` is not recommended and is not needed. |

---

## 7. Not part of this step (separate authorisation)

- Creating the Vault secret `email_service_cron_secret`.
- Setting `RESEND_API_KEY`, `EMAIL_FROM`, or a sending domain.
- Sending any real customer email.

Until those exist the drain (pg_cron job 21) is inert by design: its `CASE`
returns `NULL` when the secret is absent and it never calls the function.

---

## 8. Independent review checklist (for the reviewer, not the author)

Answer each with file/line evidence:

1. **Tenant isolation of `queue_email`** — with a JWT present, does a
   non-member of `p_business_id` get rejected? With no JWT (trigger/cron), is
   the bypass intentional and bounded? *Assertion 15 covers both halves.*
2. **`search_path`** — every `SECURITY DEFINER` function pins
   `set search_path = public, pg_temp`. Confirm none inherits a caller path.
3. **Grants** — who can execute `queue_email` and `email_pipeline_health`?
   Is `email_pipeline_health` operator-gated, and does a non-operator get
   `{authorized:false}` with no payload?
4. **Invitation trigger** — can it be used to enumerate whether an address
   exists in another tenant? Does the duplicate-suppression query read only
   `new.business_id`?
5. **Join URL** — is the base URL trusted configuration, or derived from
   request input?
6. **Failure visibility** — can a template miss or provider failure still
   vanish? (Assertions 6 and 13.)
7. **Ledger writes** — are `email_events` client grants unchanged (no new
   browser write path)?
8. **Idempotency** — does a second application change anything?

Author's self-review is recorded in PR #957. It is **not** independent
validation and does not satisfy this section.
