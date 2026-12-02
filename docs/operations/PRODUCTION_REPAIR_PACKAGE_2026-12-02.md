# PRODUCTION REPAIR PACKAGE — 2026-12-02

**Evidence baseline:** `54d9791`
**Status:** READY FOR AUTHORIZATION — nothing applied, nothing written
**Approval model:** two independent packages. Authorizing A does not authorize B.

---

## Provenance of the evidence this package rests on

| Artifact | Commit | Content |
|---|---|---|
| `CANONICAL_SCHEMA_RECONCILIATION_REGISTER_2026-12-02.md` | `54d9791` | 246/246 tables classified |
| `schema_reconciliation_register.json` | `54d9791` | machine-readable, 246 entries |
| `WS3_PRODUCTION_REPAIR_READINESS_2026-12-02.md` | `54d9791` | frontend contracts verified from source |
| `LIVE_CONTRACT_VERIFICATION_2026-12-02.md` | `409e05` → `a03177d` | column probe, 14 application-visible breaks |
| `LIVE_DATABASE_STATE_2026-12-02.md` | `a5c4227` | object existence, ledger divergence |

All four were produced read-only against the live database and the same `main`
tree. They are consistent: the register's `ABSENT_LIVE` table (`comment_attachments`)
is the readiness package's subject, and the register's `MIGRATION_CANONICAL`
tables are the seven the drift package addresses.

---

## Corrections this preflight forced

Preflight is not ceremony. Running it changed two things we had stated:

**1. `notification_preferences` is missing six columns, not twenty-four.**
The migration's own header says the page "writes 24 in_app_*/email_*/sms_*
columns that exist in no table." Measured against `information_schema`: **17 of
the 23 already exist live.** Only `sms_marketing`, `sms_onboarding`,
`sms_payments`, `sms_reminders`, `sms_security`, `sms_tasks` are absent. The
other six names the page uses (`invoice_notifications`, `payment_notifications`,
etc.) are a *different* vocabulary that also exists live — so this table has both
naming schemes, and the migration adds the second half of one of them.

**2. The storage path convention matches.** The frontend uploads to
`${staff.business_id}/comments/${commentId}/<uuid>-<name>`, and every storage
policy tests `split_part(name, '/', 1) = cs.business_id::text`. **Match
confirmed** — the earlier "confirm the path convention" item is closed.

**3. All four affected tables are empty.** `comments`, `activity_timeline`,
`notification_preferences`, `file_attachments` each hold **0 rows**. So:
no backfill, no NOT NULL violation risk, no data-loss exposure, and the
migration's conditional `SET NOT NULL` will apply rather than fall back to the
`RAISE NOTICE` branch.

---

## Package A — `20261008200000_shadowed_schema_column_repair.sql`

### Exact scope

| Object | Operation | Count |
|---|---|---|
| `comments` | `ADD COLUMN IF NOT EXISTS` ×13, `parent_id` ×1, indexes ×4, RLS policies ×4 | 22 |
| `activity_timeline` | columns, indexes, RLS policies | same class |
| `notification_preferences` | `ADD COLUMN IF NOT EXISTS` ×23 (6 new, 17 no-op), policies ×3 | 26 |
| `comment_attachments` | `CREATE TABLE IF NOT EXISTS`, indexes ×2, policies ×3, grant | 6 |
| `files` bucket | `INSERT … ON CONFLICT DO NOTHING`, 4 storage policies | 5 |
| functions | `sanitize_comment_mentions`, `notify_comment_mentions` + 2 triggers | 4 |

### Preflight — measured, not assumed

| Check | Result |
|---|---|
| FK targets exist (`businesses`, `comments`, `file_attachments`) | **yes** |
| `comments` rows that would violate `NOT NULL` | **0** |
| `activity_timeline` rows | **0** |
| `notification_preferences` rows | **0** |
| `file_attachments` rows | **0** |
| `files` bucket exists | **no** (created by this package) |
| Preference payload vs migration columns | **23 / 23 exact match, zero drift** |
| Storage path vs policy test | **match** |
| Idempotent (`IF NOT EXISTS` / `DROP POLICY IF EXISTS` before every create) | **yes** |
| Destructive statements (`DROP TABLE`, `DROP COLUMN`, rename) | **none** |

### Backup

All four tables are empty, so there is no row-level backup to take. Before
applying, capture the schema state for comparison:

```sql
-- run before and after; diff the two outputs
select table_name, column_name, data_type, is_nullable
  from information_schema.columns
 where table_schema = 'public'
   and table_name in ('comments','activity_timeline','notification_preferences','comment_attachments')
 order by table_name, ordinal_position;
```

### Rollback

The package is additive; rollback is dropping what it created, which loses no
data because the tables were empty:

```sql
drop table if exists public.comment_attachments;
drop trigger if exists trg_sanitize_comment_mentions on public.comments;
drop trigger if exists trg_notify_comment_mentions  on public.comments;
drop function if exists public.sanitize_comment_mentions();
drop function if exists public.notify_comment_mentions();
drop policy if exists "files_comment_read"   on storage.objects;
drop policy if exists "files_comment_insert" on storage.objects;
drop policy if exists "files_comment_update" on storage.objects;
drop policy if exists "files_comment_delete" on storage.objects;
-- leave the bucket: deleting it is destructive and unnecessary to roll back code
```

Do **not** drop the added columns as a rollback step. They are the repair; if the
package must be reverted, revert the frontend first, then decide on the columns.

### Post-application verification

Run each; each must return the stated shape.

```sql
-- 1. the shapes the pages depend on
select column_name from information_schema.columns
 where table_schema='public' and table_name='comments'
   and column_name in ('content','entity_type','entity_id','parent_id','mentions','is_edited');
-- expect 6 rows

-- 2. the six sms columns
select count(*) from information_schema.columns
 where table_schema='public' and table_name='notification_preferences'
   and column_name like 'sms\_%';
-- expect 6

-- 3. the attachment table and its FKs
select count(*) from information_schema.table_constraints
 where table_schema='public' and table_name='comment_attachments' and constraint_type='FOREIGN KEY';
-- expect 4

-- 4. the bucket
select id, public from storage.buckets where id='files';
-- expect ('files', false)

-- 5. RLS still on everywhere it was
select relname, relrowsecurity from pg_class
 where relnamespace='public'::regnamespace
   and relname in ('comments','activity_timeline','notification_preferences','comment_attachments');
-- expect relrowsecurity = true for all four
```

**Behavioural verification, not just schema** — after applying, exercise the page:
load a case's comments, post one, edit it, delete it, reply (thread via
`parent_id`), attach a file, open the signed URL, and toggle a preference. A
migration applying is not evidence that the page works.

### Tenant isolation review

- `comments`, `activity_timeline`, `notification_preferences` policies are
  re-keyed on `get_current_staff()` — the canonical helper, not the
  `business_id IN (SELECT id FROM businesses)` pattern that was a cross-tenant
  leak in this repository.
- `comment_attachments` insert additionally requires the comment **and** the file
  to belong to the same business as the row — stronger than a membership check.
- Storage policies key on the first path segment, which the frontend sets to the
  caller's business. A user cannot read another business's attachments by
  guessing a path.

**Residual risk to accept explicitly:** `notify_comment_mentions` fires on every
comment insert and writes notifications. If it is slow, it slows comment posting.
It is `SECURITY DEFINER`; verify its body does not trust caller-supplied ids.

---

## Package B — `…_repair_shadowed_branding_and_capture_columns.sql`

| Object | Change |
|---|---|
| `business_branding` | `+ custom_name TEXT`, `+ custom_tagline TEXT` (both nullable) |
| `meeting_captures` | `+ deleted_at TIMESTAMPTZ`, `+ idx_meeting_captures_live` (partial) |

**Why a new file:** re-applying `012_custom_branding` or
`20260818500000_meeting_recording_capture_phase_b` does **not** add these
columns — both declare them inside `CREATE TABLE IF NOT EXISTS`, which is a
no-op once the table exists. Verified from the file contents.

**Preflight:** `business_branding` and `meeting_captures` both exist; no NOT NULL
is added, so no row can be violated; no backfill is performed (NULL means "no
override" / "not deleted", which is the semantics the frontend expects).

**Rollback:** `drop column if exists` on the three columns; drops nothing that
predates the package.

**Post-application verification:**
```sql
select column_name from information_schema.columns
 where table_schema='public' and table_name='business_branding'
   and column_name in ('custom_name','custom_tagline');       -- expect 2
select column_name from information_schema.columns
 where table_schema='public' and table_name='meeting_captures'
   and column_name='deleted_at';                               -- expect 1
```

**What B does not do:** it does not converge the branding table. Live keeps
`brand_name`/`tagline`/`brand_pattern`; the chain adds `custom_name`/
`custom_tagline`. That is a `COMPATIBILITY_REQUIRED` decision (register), not a
repair. B closes the frontend-visible gap only.

---

## Authorization gates

| Gate | Package | Authorizes | Does not authorize |
|---|---|---|---|
| G1 | A | `20261008200000` on production | B, any frontend change, any deployment |
| G2 | B | the shadowed-column repair | A, the branding reconciliation |

Applying either is a production DDL write. Nothing in this package has been
executed. The 13 `COMPATIBILITY_REQUIRED` tables remain untouched and are **not**
covered by either gate.

---

## What is still open after both packages

1. The 13 `COMPATIBILITY_REQUIRED` tables — each needs a recorded decision before
   any migration touches it.
2. The cost-governor semantics migration — its own gate (G3).
3. Type / nullability / constraint / index / FK comparison — Track D.
4. The appearance system — Track C, unbuilt.
5. `notify_comment_mentions` body review — recommended before G1.

