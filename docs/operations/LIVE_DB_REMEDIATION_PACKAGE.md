# Live Database Remediation Package — REVIEW ONLY, NOT APPLIED

**Status:** reviewed plan, **not executed**. No production write has been
performed. Requires explicit owner authorization before any step here runs.
**Prepared:** 2026-10-25, from a read-only session (`default_transaction_read_only = on`).
**Companion:** `docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md` row `LIVE-DB-01`.

## 1. Target of record

Recorded so the plan is reproducible **without** disclosing connection material.

| | |
|---|---|
| database | `postgres` |
| role used | `postgres` (super=false, replication=true, bypassrls=true) |
| server version | PostgreSQL 17.6 (aarch64) |
| probed at | 2026-10-25 15:27:58 UTC |
| target fingerprint | `sha256(host+db)[0:16] = 4db96fcbd0c008f7` |

No hostname, connection string, password or key appears in this document, in the
ledger, or in any report. Do not add them.

## 2. Recovery — resolved FIRST, as required

The instruction was to establish recovery before planning writes. It is
available and healthy:

| Evidence | Value | Meaning |
|---|---|---|
| `archive_mode` | `on` | WAL archiving is active |
| `archive_command` | `admin-mgr wal-push %p …` | Supabase WAL-G continuous backup |
| `wal_level` | `logical` | sufficient for PITR |
| `pg_stat_archiver.archived_count` | **46,567** | archives are landing |
| `pg_stat_archiver.failed_count` | **0** | no archive failures |
| `pg_stat_archiver.last_archived_time` | 2026-10-25 15:27:12 UTC | **46 s before the probe** |

**Conclusion:** point-in-time recovery exists and is current. This removes the
recovery blocker for a *reversible* change set.

**Residual limitation, stated honestly:** continuous archiving gives PITR to a
timestamp. It is **not** a substitute for a verified logical snapshot of the
pre-change state.

### Recovery procedure — what could and could not be tested

**Tested (passed).** A clean `postgres:15` container was built from the repo's
own migration files to prove the closure set applies and that its own
verification block executes:

- `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` applied with
  `ON_ERROR_STOP=1`; its `DO $verify$` block ran to completion (which asserts
  all four helpers are `SECURITY DEFINER`, that the `data_exports` INSERT policy
  enforces `can_export_scoped_data`, and that the trigger exists).
- Post-apply, `pg_get_functiondef(list_exportable_business_tables)` contains
  `get_current_staff` + the `owner` check → **GUARD PRESENT**.
- With a fixture `staff` row of role `staff`, the function returns **0 rows**.
  So the P0 disclosure in section 6a is genuinely closed by applying this file,
  and the closure is proven by execution rather than by reading the SQL.

**NOT tested — do not claim otherwise.** The actual PITR restore was not
exercised. `pg_dump` is not installed in this environment, and the WAL-G backup
target (its bucket and credentials) is not available here, so a restore could
not be attempted. **Continuous archiving is encouraging evidence that recovery is
possible; it is not proof that restoration will succeed.** Until a restore is
rehearsed into a scratch project, treat recovery as *available but unproven*.

**To close this gap (owner-side, no production risk):** restore the current
backup into a throwaway Supabase project and compare object counts
(537 tables / 655 functions / 1295 RLS policies) against the figures recorded
above. That is the only thing that turns "archiving is on" into "restore works".

**PITR window:** the exact retention window is a Supabase plan setting and was
**not readable** from this session. Confirm it in the dashboard before relying
on PITR for rollback.

## 3. What is actually missing (object-level, not version-level)

The version-string comparison is **structurally misleading** and must not be
used as the plan's basis:

- 251 timestamped repo files are absent from `supabase_migrations.schema_migrations`,
  yet sampled ones had their objects **present** live (`webhooks`,
  `can_access_module`, `usage_events`, `business_search`, `set_metric_target`).
- **152 of the repo's migration files are `zzz*`-named and carry no timestamp
  prefix**, so they can *never* appear in a version ledger. A version diff counts
  every one as "missing" by construction.

Measured by object instead: the chain defines **545 tables / 645 functions**;
live has **537 / 641**. 45 tables and 77 functions are genuinely absent.

Reachability was then measured by whether the frontend or an edge function
actually calls the object. **Eight are reachable:**

| # | object | kind | reached from | defining migration |
|---|---|---|---|---|
| 1 | `comment_attachments` | table | `CommentsAndTimeline.tsx` (2 sites) | `20261008103000_comment_attachments_and_mention_notifications.sql` |
| 2 | `record_business_capture` | fn | `src/` (2 sites) | `zzzzzz_capture_emitter.sql` |
| 3 | `staff_visible_birthdays` | fn | `src/` (2 sites) | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| 4 | `my_security_events` | fn | `src/` (1 site) | `zzzc_my_security_events.sql` |
| 5 | `record_announcement_view` | fn | `src/` (1 site) | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| 6 | `staff_hr_sensitive` | fn | `src/` (1 site) | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| 7 | `can_export_business_data` | fn | edge function | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| 8 | `reconcile_email_campaign` | fn | edge function | `20261010100000_email_events_processing_claim.sql` |

All eight were confirmed absent by direct catalog query (`to_regclass` /
`pg_proc`), and **no near-name or incompatible-shape variant exists** — checked
by listing every `pg_proc` signature for each name plus `%comment%`-style class
scans. So these are true absences, not renames.

## 4. Destructiveness analysis — all seven files are non-destructive

Every `DROP` in the seven defining migrations is `DROP … IF EXISTS` against an
object the same file immediately recreates (policies, triggers, one CHECK
constraint). Measured per file:

| file | `DROP TABLE/COLUMN` | `DELETE`/`TRUNCATE` |
|---|---|---|
| `20261008103000_comment_attachments…` | 0 | 0 |
| `zzzzzz_capture_emitter.sql` | 0 | 0 |
| `…staff_directory_field_privacy.sql` | 0 | 0 |
| `zzzc_my_security_events.sql` | 0 | 0 |
| `20260914190000_harden_mass_assignment…` | 0 | 0 |
| `…export_authorization_closure.sql` | 0 | 0 |
| `20261010100000_email_events_processing_claim.sql` | 0 | 0 |

The two `ALTER TABLE` files add columns / widen constraints; neither removes
data. **No statement in the set deletes rows or drops a table or column.**

## 5. Forward plan — ordered, with preconditions and post-checks

Apply **only** the eight objects' defining migrations, in this order. Do not
replay the whole chain.

### Preconditions (all must be true before step 5.1)

- P1. Owner has authorized production writes for this specific plan.
- P2. Supabase dashboard retention window confirmed (section 2 residual).
- P3. A logical pre-change snapshot is taken of the affected schemas
  (`pg_dump --schema-only` at minimum; data snapshot of `comments`,
  `file_attachments`, `email_events`, `email_sends` preferred).
- P4. The eight objects are still absent (re-run section 3's check — the plan is
  void if the set changed).

### Ordering rationale

The five `zzz*` files sort last by name and reference objects created earlier in
the chain (`business_events`, `comments`, `file_attachments`, `staff`,
`email_events`). All those exist live, so the files can apply in isolation. Order
by dependency, not by filename:

1. `20260914190000_harden_mass_assignment_column_privileges.sql`
   → `record_announcement_view` (+2 ALTER TABLE)
2. `20261008103000_comment_attachments_and_mention_notifications.sql`
   → `comment_attachments` + its 3 RLS policies + 4 storage policies + triggers
3. `20261010100000_email_events_processing_claim.sql`
   → `reconcile_email_campaign` (+5 ALTER TABLE)
4. `zzzzzz_capture_emitter.sql` → `record_business_capture`
5. `zzzc_my_security_events.sql` → `my_security_events`
6. `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql`
   → `staff_visible_birthdays` + `staff_hr_sensitive`
7. `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`
   → `can_export_business_data`

Each file is independently idempotent (`CREATE … IF NOT EXISTS`,
`CREATE OR REPLACE`, `DROP … IF EXISTS`), so a partial failure can be re-run
without manual repair.

### Post-apply verification (must all return the expected value)

```sql
-- 1. object presence
select to_regclass('public.comment_attachments') is not null;              -- t
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname in
 ('record_business_capture','staff_visible_birthdays','my_security_events',
  'record_announcement_view','staff_hr_sensitive','can_export_business_data',
  'reconcile_email_campaign');                                             -- 7

-- 2. RLS enabled on the new table
select relrowsecurity from pg_class where oid='public.comment_attachments'::regclass; -- t

-- 3. policy count (expect 3 on comment_attachments)
select count(*) from pg_policies
 where schemaname='public' and tablename='comment_attachments';            -- 3

-- 4. tenant scoping is present, not open
select qual from pg_policies
 where schemaname='public' and tablename='comment_attachments' and cmd='SELECT'; -- get_current_staff
```

Then, as an authenticated non-owner user, confirm `comment_attachments` returns
**0 rows for another tenant** — a policy that exists but is wrong is worse than
a missing table.

### Rollback / forward-recovery

- The set is additive, so **forward recovery is preferred**: re-run the failing
  file; each is idempotent.
- If a policy proves wrong, drop that policy by name and re-create it — do not
  drop the table.
- Last resort is PITR to the pre-apply timestamp (section 2).

## 6. Security review of the eight objects — bodies read and verified

- `comment_attachments`: `ENABLE ROW LEVEL SECURITY`; SELECT/INSERT/DELETE all
  scoped through `get_current_staff()`. INSERT additionally checks the comment
  and file belong to the same business. DELETE is limited to the creator. This
  is correct tenant isolation — **no RLS weakening is proposed**.
- `my_security_events(p_limit int4)`: the contract flags it
  `security_repair_required` / `repairable: false`, so the body was read in full.
  It is `security definer`, `stable`, `set search_path = ''`, and its predicate
  is pinned to `(select auth.uid())`. It deliberately does **not** add a client
  SELECT policy to `security_audit_log` (which holds pre-auth rows no client
  policy can scope safely); the definer function is the only access path.
  `revoke all … from public, anon` + `grant execute … to authenticated`. Correct.
- `staff_hr_sensitive(uuid)`: returns full DOB / emergency contact only when the
  caller is the subject (`s.user_id = auth.uid()`) **or** the caller's role in the
  business is `owner`/`admin`. Role-gated, not merely membership-gated. Correct.
- `staff_visible_birthdays()`: returns month/day only, and the same migration
  installs an assertion that fails if the function ever returns the raw
  `date_of_birth`. Correct — and self-guarding.
- `can_export_business_data(uuid)` — **reviewed line by line.**
  `SECURITY DEFINER`, `STABLE`, `SET search_path TO 'public','extensions','auth','storage','pg_temp'`.
  Derives the caller from `auth.uid()` (never a parameter) and resolves through
  `export_authority_for_user()`, which is gated on the active flag
  (`COALESCE(s.is_active,true) AND COALESCE(s.active,true)`) so an offboarded
  member resolves to no row. **Fails closed:** `COALESCE(..., false)`. The
  arbitrary-user-id resolver `export_authority_for_user(uuid)` is correctly
  `REVOKE`d from `PUBLIC, anon, authenticated` — without that it would disclose
  another user's business and role. Correct; no change proposed.
- `reconcile_email_campaign(uuid)` — **reviewed line by line.** `SECURITY DEFINER`,
  `SET search_path = public, pg_temp`. Takes only a campaign id, reads the
  campaign's own `business_id`, and derives nothing from the caller — because it
  has **no caller**: it is invoked by the privileged email service. Access is
  controlled entirely by grants: `REVOKE ALL … FROM PUBLIC`, plus
  `anon`/`authenticated` revoked and `service_role` granted inside a
  `pg_roles`-guarded `DO` block. Failure behaviour is honest: an unknown campaign
  returns `{'status':'missing', sent:0, failed:0, pending:0}` rather than raising
  or reporting success. Missing per-recipient rows count as **failures**, not
  false success (`v_missing := GREATEST(0, contact_count − sent − failed − pending)`).
  Correct; no change proposed.
- `record_business_capture` / `record_announcement_view`: event writers; confirm
  they resolve the business from the caller, not from a parameter.

### 6a. NEW LIVE FINDING — `list_exportable_business_tables()` is unguarded in production

Found while reading the two requested bodies; **verified live**, not inferred.

**Live body** (`pg_get_functiondef`) is `SECURITY DEFINER`, `SET search_path TO
'public','pg_temp'`, and its only filter is `information_schema` — it contains
**no `get_current_staff()` and no role check**. `has_function_privilege('authenticated',
…, 'EXECUTE')` = **true**. So any authenticated member can enumerate every
business-id-bearing table in the schema, including `payroll_records`,
`staff_contracts` and the financial tables.

**Provenance.** `20260929080000_full_data_export_closeout.sql:18-25` creates the
function *without* the guard and grants it to `authenticated`. The guard was
added later by `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`, whose own
header says it exists to close "a disclosure bypass of the export authorization".
That `zzz*`-named closure was **never applied to live** — consistent with the
eight-object drift in section 3.

**Severity: P0, but a disclosure not a write.** It exposes table *names*, not
rows; row access still depends on each table's RLS. It is nonetheless a real
authorization bypass of the export surface and it is the strongest argument for
applying the closure set promptly.

**Verified by sweeping for the same class.** 323 SECURITY DEFINER functions are
authenticated-callable live. A strict filter — definer + authenticated-callable +
takes a `business_id`/`staff_id` parameter + body contains *no* authorization
reference at all — returns **exactly one** function:
`book_appointment_by_slug(...)`, which is intentionally public (the anonymous
booking page). The broader 48-row "no guard string" list is a false-positive set:
the `p_business_id` read functions (`compute_business_health`, `trust_health`,
`monthly_review`, `run_system_health_audit`, `refresh_business_metrics`) each
**do** carry a guard. Do not act on that 48-row list without reading each body.

**Ground-truth correction to an earlier static claim.** A static scan suggested
`sector_module_usage`, `usage_cross_business_adoption`, `onboarding_conversion`
and `start_trial_on_new_entitlement` had lost their revokes. Querying live shows
**all four are correctly `revoked`** for `authenticated`. The static scan was
wrong because it could not see `EXECUTE '…'` inside `DO` blocks. Lesson: for
privilege questions, query the catalog (`has_function_privilege`), never infer
from source text.

## 7. P0 closure review — isolated fix prepared, NOT applied

### 7.1 Exact live facts (all queried, none inferred)

| property | value |
|---|---|
| owner | `postgres` |
| volatility | `v` (volatile) |
| `prosecdef` | `true` |
| ACL | `{postgres=X/postgres,authenticated=X/postgres}` |
| `anon` EXECUTE | **false** |
| `authenticated` EXECUTE | **true** |
| `service_role` EXECUTE | **false** |
| leak scope | **363** of 376 business-id-bearing tables enumerable |

The enumerable set includes `avenize_payroll_runs`, `avenize_payroll_lines`,
`payroll_records`, `payroll_runs`, `legal_contracts`, `financial_audit_events`,
`payment_transactions`, `payment_requests`, `subscription_payments` and `staff`.

### 7.2 Dependency analysis — the fix IS safely isolatable

- **Dependent callers:** exactly one. `supabase/functions/export-business-data/index.ts:140`
  calls the RPC via `userClient`, which is built from the **caller's JWT** and the
  anon key (line 84). So the calling role is `authenticated`.
- **Therefore `authenticated` must KEEP EXECUTE.** Revoking it would break the
  legitimate export flow. The correct fix is a role check inside the body. (The
  live ACL confirms `service_role` holds no EXECUTE, so a revocation aimed at it
  would be both wrong and a no-op.)
- **The live body references none of the closure file's other objects** —
  verified: no reference to `export_authority_for_user`,
  `can_export_business_data`, `can_export_scoped_data` or `get_current_staff`.
  So the guard can be restored with zero dependency on the rest of the closure.
- **`get_current_staff()` exists live** with signature `() → TABLE(id uuid,
  business_id uuid, role text)` — it returns `role`, so the guard expression is
  valid without modification.
- **Sort position verified:** of 467 migrations, the new file is the **last** of
  the four that touch this function, and **no file sorting after it re-defines
  it**. So nothing can silently undo the guard.

### 7.3 The isolated fix

`supabase/migrations/zzzzzzzzzzzzzzzzzzzzz_export_table_enumeration_p0_closure.sql`
— a single `CREATE OR REPLACE FUNCTION` plus the grant preservation and a
fail-closed `DO $verify$` block. **18 statements of the closure file are NOT
included**: `export_authority_for_user`, `can_export_business_data`,
`can_export_scoped_data`, `data_exports_default_owner`, and the two
`data_exports` policies are functional work, not this P0, and bundling them would
widen production-change authorization beyond the reviewed scope.

Idempotent (`CREATE OR REPLACE` only; no DROP, no DELETE, no data change).

### 7.4 Provenance

`20260929080000_full_data_export_closeout.sql:18-25` created the function
**without** the guard and granted it to `authenticated`. The guard was written
later in `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql`, which was never
applied live.

### 7.5 Test evidence (scratch `postgres:15`, real fixtures)

Reproduced the live shape first, then applied the isolated fix:

| principal | before fix | after fix |
|---|---|---|
| `staff` member | **3 tables** | **0 tables** |
| `owner` | 3 tables | 3 tables |
| `anon` | n/a | `permission denied` |

- **Idempotent:** applied 3× total, `ON_ERROR_STOP=1`, all clean; matrix still
  `staff=0 / owner=3` afterwards.
- **Shape preserved:** `prosecdef=t`, ACL unchanged
  `{postgres=X/postgres,authenticated=X/postgres}`.
- **NEGATIVE CONTROL PROVEN:** reverting to the pre-fix body makes `staff` see
  3 tables again, and the new DB suite fails with
  `P0 NOT CLOSED: a plain staff member enumerated 3 table name(s); expected 0`.
- Durable regression suite added: `tests/database/45_export_table_enumeration.sql`
  (5 groups: preconditions, staff=0, owner>0, anon denied, shape preserved).
  Passes on the fixed DB; fails on the vulnerable DB.

### 7.6 FINDING — the export flow is ALREADY broken live, independently of this P0

`export-business-data/index.ts:126` gates on
`can_export_business_data(p_business_id)` and returns **500
`authorization_check_failed`** if the RPC errors. That function, plus
`can_export_scoped_data` and `export_authority_for_user`, are **all ABSENT live**
(queried). So the export flow currently fails closed with a 500 before it ever
reaches table discovery.

**Consequence for this P0:** the disclosure is reachable **only by a direct RPC
call**, not through the export feature — the feature does not get that far. This
does not reduce the disclosure (the RPC is callable directly by any member), but
it does mean the honest statement is: *the export feature is non-functional live,
and separately its table-discovery RPC leaks names to any member.*

**It also means the fix cannot break a working flow**, because there is no
working export flow today. Restoring export is the separate functional work in
section 5, which needs `can_export_business_data` and its two siblings applied
together with the `data_exports` policies — a coherent set, and a separate
authorization decision.

### 7.7 Recommendation

Apply **only** the isolated file in 7.3. It closes the disclosure, leaves the
grant model intact, is idempotent, is the last definer of the function, and has a
proven regression suite with a proven negative control. Do not bundle the rest of
the closure under this authorization.

**Status: prepared and tested, NOT applied. Production remains read-only.**

## 8. What this package deliberately does NOT do

- It does **not** replay the chain or run `db push`.
- It does **not** touch `schema_migrations` bookkeeping. Reconciling 251 ledger
  stamps is a separate decision with its own risk (a wrong stamp can make a
  future `db push` skip or repeat DDL); the object-level plan above does not
  depend on it.
- It does **not** apply anything. Production writes need explicit authorization.
