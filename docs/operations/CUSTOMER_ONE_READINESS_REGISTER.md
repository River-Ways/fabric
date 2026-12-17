# Customer One & Ads Gate readiness register

Status as of 2026-12-17. Every row below was established by probing the live
system, not by reading the repository. Evidence commands are included so each
claim can be re-checked.

## How this was established

Read-only inspection of the production project (`kgsgqvatyleetyquffya`) over the
database connection, plus HTTP probes of the deployed hosts and edge functions.
No production write was performed: the two DDL probes ran inside transactions
that were rolled back, and residue was asserted to be zero.

## Verified production facts

| Fact | Evidence |
| --- | --- |
| Production host is reachable, no Cloudflare challenge | `curl -sI https://avenize.com/` → `200`, `server: cloudflare`; `https://app.avenize.com/signup` → `200` |
| Live schema is fully migrated | `supabase_migrations.schema_migrations` → 495 rows, latest `20261203110734` |
| All 12 edge functions are deployed | `POST /functions/v1/<name>` → `401` (deployed, JWT-protected) for 11; `resend-webhook` → `503`; `dispatch-webhooks` → `400` |
| The canonical onboarding RPC works | `create_business_and_owner(...)` inside a rolled-back transaction with a real orphan `auth.users` row → business + owner staff row created correctly |
| 39 businesses / 39 staff / 43 auth users | direct counts |
| No business exists without a staff row; no staff row references a missing business | referential checks |
| 4 confirmed accounts have no staff row | `auth.users` LEFT JOIN `staff` — three from August, one from 2026-09-20 |
| No real customer signup after 2026-09-20 | all later accounts are `e2e-*@example.com` / `qa-*@example.com` |
| Transactional email has never sent anything | `email_events` → 0 rows |

## Customer One — track A

### Verified working

- Self-registration form, OAuth entry, email/password validation (`Signup.tsx`).
- Business creation RPC, including the owner staff row, membership and defaults.
- Invitation creation returns a token and a join URL, and the invitee can accept
  it (`create_invite` / `accept_invite` / `get_invite_info` all present and
  correctly granted to `authenticated`, denied to `anon`).
- Owner-only gating, role validation and seat checks in `create_invite`.

### Defects found and closed by this change

| # | Defect | Impact |
| --- | --- | --- |
| A1 | `public.email_events` had no `user_id` column, but `queue_email()` inserts one | **Every** transactional email raised `column "user_id" ... does not exist`. Zero emails ever queued. The canonical `CREATE TABLE IF NOT EXISTS` was a silent no-op against the pre-existing table. |
| A2 | `transactional_email_templates` held 3 unrelated keys | Every template the product requests (`welcome`, `invite`, `payment_receipt`, `payment_failed`, `subscription_activated`, `subscription_cancelled`, `notification`) was absent |
| A3 | `queue_email()` returned `NULL` for an unknown template | A missing template was a silent drop: no row, no error, no log |
| A4 | Nothing queued a welcome or invitation email | An invited employee could only join if the owner copied the link by hand |
| A5 | `notification` template absent from the committed chain | A fresh chain queued notification emails that could not be rendered |

Fixed by `20261217120000_customer_one_transactional_email_repair.sql`
(additive column, idempotent template seed, observable template-miss, welcome and
invitation triggers, vault-aware fan-out) and guarded by
`tests/database/48_customer_one_transactional_email.sql` (8 behavioural
assertions, negative-controlled).

### Still open on track A — operator action required

| # | Item | Why it blocks | Minimum action |
| --- | --- | --- | --- |
| A6 | The repair migration is not applied to production | The fix exists only in the repository | Run the reviewed chain with `SUPABASE_DB_URL` (`scripts/apply_migrations_live.sh`) |
| A7 | `email_service_cron_secret` is absent from Supabase Vault | The every-5-minute `email-service` drain job (pg_cron job 21) is a no-op without it | Create the vault secret with the same value as the edge function's `EMAIL_SERVICE_CRON_SECRET` |
| A8 | `RESEND_API_KEY` / `EMAIL_FROM` not confirmable from the repository | Delivery needs a verified sending domain | Confirm both are set in Supabase edge secrets |
| A9 | Email confirmation delivery for real signups | The one real account without membership (2026-09-20) never signed in; Supabase Auth SMTP is not observable from here | Send a test signup and confirm the email arrives |
| A10 | Three August accounts still have no membership | Pre-existing; unknown intent | Decide per account: re-invite, or delete |

`email_pipeline_health()` (added by the repair) reports A6–A8 directly once
applied: `templates_missing`, `drain_job_present`, `drain_secret_present`,
`delivery_ready`, `operator_action`. It fails closed for non-operators.

## Ads Gate — track B

| Requirement | State | Evidence |
| --- | --- | --- |
| Application reachable | PASS | `avenize.com` 200, `app.avenize.com/signup` 200, no `cf-mitigated` header |
| Edge functions deployed | PASS | 12/12 respond |
| Authentication surface | PASS (unverified end-to-end) | Login/signup render; GoTrue health responds |
| Database migrated | PASS | 495 applied |
| Tenant isolation | PASS by construction, not re-tested here | RLS + `get_current_staff()`; covered by `tests/database/*` |
| Transactional email | **FAIL** | 0 emails ever queued; A1–A8 above |
| Payment lifecycle | Deployed, unproven this session | `subscription-management`, `paystack-verify`, `paystack-webhook` respond 401 (deployed) |
| Attribution | Deployed, unproven this session | requires a real checkout |
| Consent / analytics | Not assessed this session | — |

Ads Gate verdict: **NO-GO** until A6–A8 are cleared and one real checkout plus one
real signup are observed end to end.

## Register

| ID | Track | Owner | Status | Evidence | Blocker |
| --- | --- | --- | --- | --- | --- |
| A1–A5 | Customer One | engineering | CERTIFIED (code) | 8/8 behavioural assertions on live schema + fresh chain; negative control fails without the fix | — |
| A6 | Customer One | operator | BLOCKED | migration committed, not applied | production DB apply |
| A7 | Customer One | operator | BLOCKED | `vault.decrypted_secrets` has no `email_service_cron_secret` | operator secret |
| A8 | Customer One | operator | BLOCKED | not observable from repository | provider credentials |
| A9 | Customer One | operator | BLOCKED | real signup required | SMTP + inbox access |
| A10 | Customer One | operator | OPEN | 3 orphan accounts | product decision |
| B-email | Ads Gate | engineering | BLOCKED on A6–A8 | see above | — |
| B-payment | Ads Gate | operator | NOT RUN | — | real test transaction |
| B-attribution | Ads Gate | operator | NOT RUN | — | follows B-payment |

Status vocabulary: NOT STARTED / INVESTIGATING / IMPLEMENTING / TESTING /
BLOCKED / READY FOR INDEPENDENT REVIEW / CERTIFIED / CLOSED.

## Why the previous backlog did not surface this

The defect is invisible to every gate the repository runs:

- `tsc` and `vitest` never execute SQL.
- `check_migration_apply.py` proves a migration *applies*, not that the function
  it defines *runs* — and `CREATE TABLE IF NOT EXISTS` is a legitimate no-op.
- `verify_production_contract.py` proves a table *exists*, not that it has the
  column a function writes.
- Every caller wraps the call in `exception when others then return new`, so the
  failure produced no log and no user-visible error.

Only driving the real write (insert an owner staff row, insert an invite) against
the real schema shows it. That is why the guard is a behavioural suite.

## CI attribution (PR #957)

Green on this branch: Type Check, Unit Tests, Fresh database migration chain,
contract-manifest, governance, Design Constitution, Edge Functions, UI Contract,
Session Lifecycle.

Red, and red on a clean `origin/main` worktree (`ee85366`) as well — so not
caused by this change:

| Check | Root cause on main |
| --- | --- |
| `dead-ui` | `src/components/AttendanceQuickAction.tsx:72 saveTimerSettings` has no failure message |
| `Brand Constitution` | `index.html` does not expose the canonical brand line |
| `migration-test` | `16_cross_module_journeys.sql` journey 8 raises `NOT_AUTHORIZED` from `link_entities` → `assert_business_access` |
| 20-point launch security gate, `asal5-security`, Semgrep, TruffleHog, Gitleaks, MobSFscan, npm audit, `dependency-review`, Security invariants, Dependency hygiene, Workers Builds, android, ios, preview | identical failure set on `#936`, which shares none of this branch's commits |

`contract-manifest` and `governance` were also red on main and are now green
here: the committed constitution manifests were stale against HEAD (issue #864)
and the generator is deterministic.

### Concrete recommendation for the backlog

`migration-test` cannot go green on main without the `link_entities` closure,
and that closure already exists inside PR `#939`
(`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_link_entities_internal_caller_final_closure.sql`).
Extract that single migration and land it on its own; the other ~119 files in
#939 are a separate concern and should not be a prerequisite for a green chain.

---

## Addendum 2026-12-17 (post-review): migration history, ordering decision, delivery facts

### 1. The "495 applied" figure does not mean what it looks like

Direct comparison of `supabase_migrations.schema_migrations` against the
repository:

| Measure | Value |
| --- | --- |
| Repo migration files | 470 |
| Production `schema_migrations` rows | 495 |
| Repo files recorded in production **by name** | **29** |
| Repo files **not** recorded in production | **441** |
| Production rows with **no repo file** | **432** (a legacy lineage: `fabric_*`, `m001_*`, `p0_*`, `zzzc_my_security_events`) |

Production was built from a different, largely untracked lineage. The repo's
numbered chain has never been the record of what production contains.

**This is the systemic cause of the email defect**, and probably of others: a
migration containing `CREATE TABLE IF NOT EXISTS public.email_events (...)` is a
silent no-op against a table that already exists with a different shape, so the
`user_id` column the writer needs never landed — while every gate reported the
table as healthy because the table does exist.

It also means **`scripts/apply_migrations_live.sh` must not be run against
production as-is**: it would replay 441 migrations that production has already
absorbed in substance, on a schema that differs from a fresh chain.

### 2. Ordering decision

The migration was renamed
`20261117090000_…` → **`20261217120000_customer_one_transactional_email_repair.sql`**.

Rationale:

- It now sorts **after every repo migration** (highest repo version was
  `20261119220000`) and **after the highest version production has recorded**
  (`20261203110734`), so no ordering inversion remains for any runner.
- It still sorts **before the `zzz*` closure files**, which must keep the last
  word on grants and security.
- Checked: no `zzz*` closure re-declares `queue_email`; the only closure that
  touches these tables (`…_money_table_write_lockdown_closure.sql`) revokes
  client `INSERT/UPDATE/DELETE`, which a `SECURITY DEFINER` writer bypasses by
  design. The repair is not reverted by anything that runs after it.

**Safe production sequence (recommended):** apply this **single** file, not the
chain. It is additive and idempotent (verified on the live shape and on a fresh
chain), so it cannot depend on position. Adopting a tracked baseline for
production is a separate, larger decision recorded as an open item.

### 3. Delivery pipeline — verified facts, not assumptions

| Link | Verified state |
| --- | --- |
| pg_cron drain | Job **21**, `*/5 * * * *`, **active**; calls `email-service` with `action=process, limit=25` and header `x-cron-secret` |
| Vault | **No `email_service_cron_secret`** (no email/resend secret of any name). The job's `CASE` therefore evaluates to `NULL` and **never calls the function** — the drain is inert |
| Edge function env | `email-service` requires `RESEND_API_KEY`, `EMAIL_FROM`; compares `x-cron-secret` to `EMAIL_SERVICE_CRON_SECRET` |
| Missing provider key | Recorded, not silent: the function sets `status='failed', error='RESEND_API_KEY not configured'` |
| `email_pipeline_health()` | Not yet in production (added by this migration) — it reports exactly the Vault and cron gaps above |

**Email delivery is NOT proven.** No real email has been sent or received. A
queued row proves the write path; it does not prove delivery.

### 4. Test inventory (14 assertions, all behavioural)

1 `user_id` exists · 2 templates seeded · 3 founding-owner welcome with canonical
link · 4 welcome is once-per-business · 5 invitation queues an absolute join URL ·
6 missing template is a visible failure · 7 known template queues a drainable row ·
8 health fails closed for non-operators · 9 already-expired invitation sends
nothing · 10 duplicate live invitation sends once and keeps both rows ·
11 re-invite after use sends again · 12 malformed recipient writes no row ·
13 provider failure is recorded and can be requeued · 14 a later owner gets no
second welcome.

Passing on the live schema (transactional, rolled back, residue zero) and on a
fresh `postgres:15` chain (470/470 migrations). Negative control fails at
assertion 1 when the migration is absent.

### 5. CI attribution at the exact base SHA (`ee85366`)

Check runs recorded on the base commit itself — not an assumption from matching
names:

| Check | On `ee85366` (base) | On this PR | Attribution |
| --- | --- | --- | --- |
| Gitleaks secret scan | failure | failure | pre-existing |
| MobSFscan source security | failure | failure | pre-existing |
| TruffleHog secret scan | failure | failure | pre-existing |
| Workers Builds: fabric | failure | failure | pre-existing |
| npm high/critical dependency audit | failure | failure | pre-existing |
| Unified contract and engineering gate | failure | — | pre-existing |
| health-check / sentinel | failure | — | pre-existing |

Checks that do not run on `main` at all (so the base SHA cannot attribute them)
were reproduced locally on a clean `ee85366` worktree:

| Check | Local result on clean main |
| --- | --- |
| `dead-ui` | FAIL — `AttendanceQuickAction.tsx:72 saveTimerSettings` |
| `Brand Constitution` | FAIL — `index.html` missing the canonical brand line |
| `migration-test` | FAIL — `16_cross_module_journeys.sql` journey 8, `NOT_AUTHORIZED` from `link_entities` |
| `governance` registries step | FAIL — stale manifests; **fixed here** |

**Two flaky/infra failures identified with their real cause:**

- `Edge Functions Type Check` — `deno.lock` integrity mismatch for
  `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` (expected `c38da5dd…`,
  actual `ebce3cd5…`). This is upstream esm.sh content drift, not this branch:
  the *same* check passed on commit `fddd95f` and failed on `82a479e`, which
  changed only a Markdown file. `governance` fails on the same check via
  `edge.functions`. Fix is a deliberate `deno.lock` regeneration, proposed as its
  own change rather than folded into this one.
- `governance` otherwise passes: `Verify governance registries are committed`
  went green after the manifest refresh in this PR.

### 6. Register update

| ID | Status | Note |
| --- | --- | --- |
| A1–A5 | **FIXED + VERIFIED** | 14/14 behavioural assertions, both environments, negative-controlled |
| A6 apply | **OPERATOR ACTION REQUIRED** | apply the single file, not the chain (see §2) |
| A7 vault | **OPERATOR ACTION REQUIRED** | create Vault secret named exactly `email_service_cron_secret`, value = edge function `EMAIL_SERVICE_CRON_SECRET` |
| A8 resend | **OPERATOR ACTION REQUIRED** | confirm `RESEND_API_KEY` + `EMAIL_FROM` in edge secrets, and a verified sending domain |
| A9 real email | **BLOCKED** | needs A6–A8, then one real welcome and one real invitation received |
| A10 orphans | OPEN | 3 accounts from August |
| Deno lock | **FIXED? no — IDENTIFIED** | separate PR: regenerate `deno.lock` |
| `link_entities` | **BLOCKED on #939** | extract that one closure migration |
| Independent review | **NOT OBTAINED** | this PR is ready for it; no second reviewer agent was available |

Delivery remains **NOT CERTIFIED**. Ads Gate remains **NO-GO**.
