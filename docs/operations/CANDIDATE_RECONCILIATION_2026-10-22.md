# Pre-ads candidate reconciliation — 2026-10-22

**Status:** two competing candidates reconciled into one. Advertising gate
unchanged: **NO-GO**. Production freeze active; every check here was local or
read-only.

## Why this document exists

Two branches both called themselves the pre-ads release candidate, as **siblings**
off the same merge-base `a31bba7b`. Each was missing work the other had, and
each carried a different migration count. A release certificate cannot be
assembled from either one alone.

| candidate | SHA | migrations | merge-base |
| --- | --- | --- | --- |
| `release/pre-ads-final-certification` | `81395a8b` | **490** | `a31bba7b` |
| `reconcile/pre-ads-final-certification` | `46f8f73a` | **493** | `a31bba7b` |
| `fix/org-unit-write-boundary-convergence` (PR #592) | `b33e87d7` | 487 | — |

`origin/fix-592` and `origin/main` are both **ancestors** of the release
candidate, so it is a linear superset of them. The reconcile candidate is a
sibling: neither is an ancestor of the other.

The owner's 490 figure is the release candidate; the 487 figure was this
branch. Both were accurate — they were measuring different trees.

## What each candidate had that the other lacked

**release (490) had:**
- `81395a8b` — the fail-closed **ALTER-before-CREATE ordering preflight**
  (`scripts/check_convergence_order_dependencies.py`), which catches a
  convergence apply set whose `ALTER` runs before the `CREATE` that defines the
  column. Without it the payment-entitlement closure is silently ordered wrong.
- `c5fb25f7` — the read-only production reconnaissance findings.

**reconcile (493) had:**
- `230a7699` — **public-booking cross-tenant leak closure** (see below) and the
  account-deletion scheduler auth repair.
- `57b754ba` — browser-storage gate + its local-CI parity gap.

Neither was complete. This merge takes the release-side commits onto the
security-fixed candidate.

## The P0 this reconciliation found

`043_signatures_appointments_schema.sql` ships two RLS predicates that hold for
**every** role:

```sql
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT USING (business_id = (SELECT business_id FROM public.get_current_staff())
                     OR is_active = TRUE);
CREATE POLICY "appointments_public_select_by_ref" ON public.appointments
  FOR SELECT USING (booking_reference IS NOT NULL);
```

Neither predicate can identify a caller: anon has no staff row, so the first
disjunct is false and `OR is_active = TRUE` carries the whole decision; and
`booking_reference IS NOT NULL` is true for every real booking.
`041_business_insert_policy.sql` additionally leaves `GRANT ALL ... TO anon` on
`businesses` and `staff`, which includes `TRUNCATE` — and TRUNCATE is not
subject to row-level security at all.

**Measured on fresh replays of each chain** (two businesses, two services, two
appointments; then read as `anon`):

| candidate | anon SELECT on `services` | anon SELECT on `appointments` | rows visible | tenants visible | verdict |
| --- | --- | --- | --- | --- | --- |
| release (490) | `t` | `t` | 2 services, 2 appointments | **2** | **LEAKS** |
| reconcile (493) | `f` | `f` | `permission denied` | — | CLOSED |
| merged | `f` | `f` | `permission denied` | — | CLOSED |

So the release candidate, if shipped as-is, would expose every tenant's active
services and every tenant's appointment notes — including other customers'
notes — to any anonymous caller holding the publishable key.

The fix is the reconcile-side closure
(`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql`),
which is correct in shape: it drops the permissive policies, revokes anon
per-verb, and moves the public read onto a `SECURITY DEFINER` RPC parameterised
by the business being booked (the same shape `book_appointment_by_slug` already
uses for the write path).

### Is this leak live?

Not exploitable on live **today**, but for an accidental reason. A live anon
read returns:

```
42501  permission denied for function get_current_staff
```

The permissive policy cannot even be evaluated because anon lacks EXECUTE on
`get_current_staff` — the `OR is_active` branch never gets the chance to widen
the result. **That protection is a migration away from disappearing:**
`20260825180000_live_gaps_repair.sql` grants `get_current_staff()` to `anon`.
The convergence apply set is exactly a set of migrations of that kind. Applying
it without the reconcile-side closure first would turn a currently-masked leak
into a live one. This ordering constraint is the single most important thing in
this document.

## Merged candidate

Commit `744555d0` on branch `merge-test` (worktree `/tmp/wt-merge`):
`46f8f73a` + cherry-picked `81395a8b`, `c5fb25f7`.

One conflict: `docs/operations/PRODUCTION_RECONNAISSANCE_2026-10-22.md` exists
only on the release side and the cherry-pick reported modify/delete. Kept the
release version.

**Verified on a fresh `postgres:15`:**
- chain applies **493/493, 0 failed**
- anon SELECT denied on both tables; the leak test that measures 2 tenants on
  the release candidate measures *permission denied* here
- CL-49 closure applied: `create_invoice` carries the
  `COALESCE(p_business_id, ...)` guard (`still_has_raw_guard = 0`)
- convergence preflight present; reconnaissance doc present

- **full local gate matrix: 30 PASS / 0 FAIL / 0 BLOCKED**; unit suite
  **1659 passed**; migrations apply gate PASS (evidence in
  `.artifacts/local-ci/`)

## Commits on the merged candidate

| SHA | what |
| --- | --- |
| `744555d0` | merge release's convergence preflight + recon doc onto reconcile |
| `6692afb3` | union the booking + account-deletion closures into the security repair set |
| `1bf963a8` | privilege separation plan + empirical leak proof |
| `9ba749da` | port the exit-2 (inconclusive vs drift) verifier fix |

## The convergence plan is stale and must not be applied

While making the booking closure a *required* member of any approved set, the
validator was run against the committed `convergence_plan.approved.json` and
**refused it**, naming six omitted repairs:

```
zz…_function_privilege_closure.sql
zz…_payment_entitlement_schema_closure.sql
zz…_create_audit_event_not_null_closure.sql
zz…_public_booking_tenant_isolation.sql            (required as of 6692afb3)
zz…_account_deletion_cron_auth_rpc_closure.sql     (required as of 6692afb3)
20261022090000_account_deletion_scheduler_auth_repair.sql  (required as of 6692afb3)
```

The first three were already missing **before** this session's change, so the
committed plan would never have passed its own validator — the apply set was
stale regardless. Regenerating it needs a live drift report, which needs
owner-approved read access.

## The ordering hazard, proven

Both candidates replayed from scratch on `postgres:15`, then
`GRANT EXECUTE ON FUNCTION public.get_current_staff() TO anon` applied (what
`20260825180000_live_gaps_repair.sql` does at line 38 — verified by reading the
file, not inferred):

| candidate | read as `anon` | result |
| --- | --- | --- |
| release (490) | `count(*) FROM services` | **2** |
| | `count(*) FROM appointments` | **2** |
| | `count(DISTINCT business_id) FROM services` | **2 tenants** |
| merged | `count(*) FROM services` | `ERROR: permission denied for table services` |

So the release candidate leaks two tenants' services and appointment notes to
anon once the grant lands, and the merged candidate does not. The difference is
whether one file is in the set — which is why it is now a required member.

## Still open

- The merged candidate is **local only**. No push (repo policy).
- Commit-level provenance of the live bundle (CL-11/CL-17) is unverified — the
  recorded hash equality does not reproduce. See the closure ledger.
- The three genuine production blockers are unchanged: live DB convergence
  (needs owner-approved DB access), edge-function redeploy
  (`SUPABASE_ACCESS_TOKEN`), and the account-level GitHub Actions runner
  outage.


## Upgrade rehearsal: re-run, and what it actually proves

The rehearsal was **re-run independently on this candidate** rather than trusted
from the PR body. Result: **23 of 23 reviewed migrations apply, 55 of 55
assertions pass, 0 FAIL**. The "8 of 23 fail" headline on #593 described the
state before the ordering fix landed; it no longer reproduces.

The rehearsal is not a formality — it is the only check that builds a
production-faithful baseline (drops the 16 recorded drifted columns, recreates
the permissive pre-closure export policies, drops the 8 recorded missing
objects) and then applies only the reviewed set. A fresh-chain apply cannot
detect an upgrade defect, because a fresh chain never has the drift.

## The apply is hard-blocked, and that is correct

`validate_convergence_plan.py` **refuses the committed approved set** (exit 11):

```
reviewed set omits security-critical repair migration(s):
  zz…_function_privilege_closure.sql
  zz…_payment_entitlement_schema_closure.sql
  zz…_create_audit_event_not_null_closure.sql
  zz…_public_booking_tenant_isolation.sql
  zz…_account_deletion_cron_auth_rpc_closure.sql
  20261022090000_account_deletion_scheduler_auth_repair.sql
```

`apply_convergence_plan.sh` calls the validator first and exits non-zero before
touching the database, so **nothing would be applied**. The plan being stale is
therefore a blocker, not a live hazard — but it does mean the convergence path
cannot run until the plan is regenerated.

Regenerating is itself blocked:

```
$ python3 scripts/plan_migration_convergence.py
REFUSED: drift reports are placeholders, not a live probe:
  - verification_report target=https://example.supabase.co
```

The committed `verification_report.json` carries a placeholder target, so the
generator correctly refuses to plan from it. A real regeneration needs a live
probe with a key that can reach every object.

## The ordering preflight has a blind spot, and it is the same one

`check_convergence_order_dependencies.py` reports 12 columns altered by the set
that the set does not create, under the heading:

> `must pre-exist in the target`

That is an **assumption, not a check**. It is true only if the target already
has the object — and the whole premise of a convergence apply is that it does
not. The rehearsal falsifies it: `teams.code`, `staff.functional_role_id` and
`security_audit_log` are each referenced by a reviewed migration, and each is
created only by a migration *outside* the set (`039_operations_backbone.sql`,
`027_functional_roles.sql`, `999_security_fixes.sql`).

The preflight passes today because the objects happen to exist on the fresh
chain it inspects. On a production-faithful baseline they do not, which is
exactly the shape the rehearsal caught. Converting that INFO line into a checked
assertion requires a machine-readable record of what the target actually
contains; that record does not exist in the repository yet.


## Live read-only verification, 2026-10-23

Run against production with credentials self-calibrated from the deployed bundle
(`app.avenize.com` serves `assets/index-CEYPXjZy.js` → `kgsgqvatyleetyquffya.supabase.co`).
No writes.

### Contract: BROKEN, and it now says so

```
ok 529 | missing 18 | drift 1 | unknown 10
edge missing: maxkb-knowledge
preflight failed: export-business-data
RESULT: CONTRACT BROKEN
```

The 18 missing objects are **all deployment drift** — 17 functions and 1 table,
every one of them defined in a committed migration and repaired by the reviewed
convergence set:

| missing | defined in |
| --- | --- |
| `comment_attachments` (table) | `20260825180000_live_gaps_repair.sql` |
| `get_public_booking_availability`, `get_public_booking_context` | `zz…_public_booking_tenant_isolation.sql` |
| `can_export_business_data`, `can_export_scoped_data` | export closure |
| `settle_verified_paystack_payment`, `settle_verified_paddle_subscription` | atomic settlement |
| `account_deletion_cron_authorized`, `apply_verified_paddle_lifecycle` | account deletion closure |
| `demand_funnel`, `my_security_events`, `record_announcement_view`, `record_business_capture`, `reconcile_email_campaign`, `post_goods_receipt`, `save_draft_purchase_order`, `staff_hr_sensitive`, `deactivate_org_unit` | respective closures |

This is the same set the convergence plan repairs, which is why the plan being
stale matters: the repairs are correct, they simply have not been applied.

One signature drift: `save_meeting_decision` — manifest wants 4 args
(`p_meeting_id, p_decision_text, p_rationale, p_status`), live has 3
(`p_decision_text, p_meeting_id, p_rationale`). This is CL-46, and the reviewed
set contains its closure.

The 10 unclassified objects are the edge functions plus anything the publishable
key cannot reach. The probe reports them rather than ignoring them, which is the
fix from this session: previously they were excluded from the verdict and this
run would have printed `CONTRACT HOLDS` while 18 objects were absent.

### Public site: coherent

| route | status |
| --- | --- |
| `/`, `/pricing`, `/features/crm`, `/privacy`, `/terms`, `/login`, `/signup` | 200 |
| `/robots.txt`, `/sitemap.xml`, `/llms.txt`, `/security.txt` | 200 |
| `/about` | 404 — route does not exist; not a broken link (no sitemap entry) |

**50 of 50 sitemap URLs return 200** (all checked, not sampled). No orphaned or
dead public routes found.

### Authentication: live and correct

App-host routes all 200 (`/`, `/login`, `/signup`, `/auth/callback`, `/app`,
`/onboarding`). OAuth initiate verified end to end at the provider boundary:

```
GET /auth/v1/authorize?provider=google&redirect_to=https://app.avenize.com/auth/callback
→ 302 https://accounts.google.com/o/oauth2/v2/auth?...&state=7b6731fe-…
```

The provider is enabled, the redirect targets the canonical app host, and a PKCE
`state` is issued. `resolveAuthRedirectOrigin` (src/lib/productionDomain.ts)
returns the runtime origin first so the code verifier stays readable on the
origin that started the flow — the documented cause of "PKCE code verifier not
found in storage" is structurally avoided. Completing a real authenticated round
trip still needs an interactive browser session and a test identity.

### CI: still an allocation failure, not a code signal

Sampled runs report `runner_id: null` with the job never executing. That is
failure **before** runner allocation, so it cannot distinguish a passing test
from a failing one. All code evidence in this document is local, not CI.

---

# Part 2 — Live catalog reconciliation (2026-10-23)

The REST probe undercounts, and the reason is structural. `table_exists()` treats
any non-404 HTTP status as "present", so an RLS-locked table with no client policy
answers 401 and is reported as existing; the `frontend_referenced=False` filter
then removed `security_audit_log` from the sweep entirely, making the absence
invisible twice over. (The bootstrap line reached the correct answer for that
object by a different route: `GET /rest/v1/security_audit_log -> 404`.)

`scripts/verify_production_contract_db.py` reads `pg_catalog` instead, over the
read-only connection, and pins `default_transaction_read_only = on` so an
accidental write fails with 25006. It was controlled against a database carrying
the full 494-migration chain, which must report 0 missing / 0 drift before it is
trusted against production. Two bugs surfaced only because of that control:

- `pg_get_function_arguments` renders DEFAULTs, and a default can contain a comma
  (`p_period_start date DEFAULT ((now())::date), p_period_end date`), so naive
  splitting produced three fragments from two parameters. Split at depth 0 only.
- The hand-maintained manifest lists objects a later migration removes on purpose
  (`track_event`, dropped by `111_analytics_events_reconciliation.sql`). Reporting
  those as MISSING creates an item that can never be repaired. Hence
  `--reference-dsn`, which compares against a database carrying the whole chain.

Against production the catalog probe reports **132 missing** (88 functions, 43
tables, 1 view) and 5 signature drifts. This is not a privilege artifact: the
connection is `postgres`, the owner, so `information_schema` is unfiltered, and
`pg_class` confirms independently. Production carries 537 tables against the
chain's 543.

Production is also a **partial, unrecorded apply**: it records 480 of 494
migrations, with `023 037 038 039 040 045 046 056 060 078 109 111 998 999` all at
zero, yet it has `company_home_blocks`, which only `023` creates. The ledger and
the schema disagree, so a plan derived from either alone is unsound.

# Part 3 — Merge of the two lines, and the plan that still does not converge (2026-10-23)

Two lines of work ran against the same production database and reached different
numbers. Part 2 is the catalog line; the bootstrap line (commits `75b0ebaf`
through `64abdb07`) is the other. Both are correct for what they measure, and
neither supersedes the other, so they are merged rather than chosen.

## Why the numbers differ: scope, not correctness

| | REST probe | catalog probe |
|---|---|---|
| objects checked | 535 (`frontend_referenced` or `backend_referenced`) | 1217 (all) |
| reported missing | 18 | 132 |
| measurement | HTTP status on a PostgREST endpoint | `pg_catalog` row |

Of the 132 the catalog probe reports, **13 are inside** the REST probe's scope and
**119 are outside** it. The REST probe is not wrong about the 13; it is silent
about the 119. Neither figure is a superset of the other's meaning, so both
probes are kept.

The `security_audit_log` disagreement is the sharpest case and is now settled:
the table is **absent** from production. The bootstrap line proved it two ways —
direct metadata inspection and `GET /rest/v1/security_audit_log -> 404` — and the
catalog probe agrees (`pg_class` has no such row). My earlier reading of a 401 as
"present" was wrong for this object: the REST probe never checked it at all,
because `frontend_referenced=False` excluded it from the sweep.

## What the merge keeps

- `verify_production_contract_db.py` — catalog read, `default_transaction_read_only = on`, `--reference-dsn` for deliberately-dropped objects.
- `--target-db` in the ordering checker — verifies a SQL-body table dependency against the real target instead of assuming it.
- `zzzb_security_audit_log_bootstrap.sql` — **theirs, kept.** Creates the table and its REVOKE together and widens an existing table additively. My `zzzb0_security_audit_log_storage.sql` is **dropped**: it used a plain `CREATE TABLE IF NOT EXISTS`, which leaves a pre-existing table under the wrong shape. Theirs is strictly more robust.
- `check_reviewed_set_table_coverage.py` and `test_convergence_set_table_self_sufficiency.py` — theirs, kept.

## Neither plan converges production

The merged 30-migration set was applied to a production replica built from a
sectioned `pg_dump --schema-only` of the live database (PostgreSQL 17 to match
17.6). It aborts **7 of 30**. Each cause was then verified **directly against
production**, so none is a replica artifact:

| assumed by the set | in production |
|---|---|
| `teams.code` | **absent** (production has `business_id color created_at department_id id is_active name`) |
| `staff.functional_role_id` | **absent** |
| `enforce_subscription_checkout_rate_limit()` | **absent** |
| `cost_governor_resolve_plan(uuid)` | **absent** |
| `is_business_member(uuid)` | **absent** |

The failure mode is the same class the bootstrap line found for
`security_audit_log`, repeated across the set: it assumes helpers and columns that
production does not have. Several are unguarded rather than conditional —

```sql
GRANT INSERT (name, code, color, department_id, description)
  ON TABLE public.teams TO authenticated;
```

aborts on a column that is not there, where `... IF NOT EXISTS` or a guard would
skip. `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` aborts on the same
`teams.code`, and `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql`
on the missing rate-limit function.

A third abort is a **guard working correctly**, and should not be "fixed":
`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` raises

> tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still
> accepts `p_business_id` without a membership guard

That is a real authorization finding the set is refusing to paper over. It needs
the offending RPC named and repaired, not the guard relaxed.

## What is required before a real payment

Unchanged in substance from Part 2, now with the dependency class named:

1. A convergence plan whose every member resolves its dependencies — columns,
   helper functions and tables — against production, not against a fresh chain.
2. Every statement idempotent or guarded, so a re-apply skips rather than aborts.
3. The tenant-RPC authorization finding resolved at its source.
4. Rehearsed to 0 missing / 0 drift on a production replica.
5. `settle_verified_paystack_payment` present with correct grants.
6. Then Phases 4 and 5 of the directive.

---

# Part 4 — Independent review findings, reproduced (2026-10-23)

Two findings from independent review are confirmed, and one is worse than
reported. Both are reproduced on a production-derived replica (533 tables,
PostgreSQL 17), and both are verified against the live catalog.

## Finding 1 — the closure would replace a working guard with a broken one

`assert_business_access(uuid)` exists in production and enforces membership
directly against `staff`:

```sql
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING errcode='42501'; END IF;
IF p_business_id IS NULL OR NOT EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active = true
) THEN RAISE EXCEPTION 'Not authorized' USING errcode='42501'; END IF;
```

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` — **in the reviewed
set** — replaces that body with one that delegates to
`is_business_member(p_business_id)`. Production does not have
`is_business_member`, and **no migration in the reviewed set creates it**. Its
only definition in the repository is `zz_rpc_role_authorization_closure.sql`,
which is **not in the set** and **not recorded as applied in production**.
`has_business_role`, its sibling in the same file, is likewise absent.

So the closure trades a working authorization boundary for a call to a function
that does not exist. The reviewer's warning — "simply creating a permissive
replacement function to satisfy the dependency would be unacceptable" — is the
right constraint, and it is the tempting shortcut here.

## Finding 2 — the intermediate state, captured

The reviewer measured the closure's predicate against the **current live
catalog** and found zero offending functions, correctly inferring that an earlier
migration must introduce them. It does. Captured at the point of failure, by
applying the set up to but not including the closure:

- **72** SECURITY DEFINER functions are authenticated-callable, accept
  `p_business_id`, and carry no membership guard.
- The closure's injection pass guards **64** of them (128 functions now call
  `assert_business_access`, up from 60).
- **8 remain** and the assertion fires. All 8 are `LANGUAGE sql`, whose body
  Postgres validates at CREATE, so the `pg_get_functiondef`/`overlay` injection
  cannot rewrite them:

  `company_tree`, `has_open_recommendation`, `intelligence_capacity`,
  `intelligence_process_bottlenecks`, `intelligence_risk_anomalies`,
  `recommendation_effectiveness`, `recursive_neighbors`, `resolve_canonical`

On the **full chain** all 8 are guarded, by `zz_rpc_tenant_guards_closure.sql` and
`zz_rpc_role_authorization_closure.sql` — both outside the set. That is exactly
why a fresh-chain rehearsal passes and production does not: the fresh chain has
the guard migrations the set omits.

## The severity is worse than "the migration aborts"

The abort is **not atomic**, and that is the finding that matters most. Applying
the closure two ways on identical replicas:

| apply path | after the failure |
|---|---|
| `--single-transaction` (`apply_convergence_plan.sh`) | original `staff`-table guard intact, 60 callers — **safe** |
| plain `psql -f` (`check_migration_apply.py`) | `assert_business_access` **redefined to the missing helper**, 128 callers broken — **unsafe** |

In the second case the file fails partway: the `CREATE OR REPLACE` at line 99
commits, then the assertion at line 260 raises. The database is left with an
authorization helper that cannot execute, reached by 128 callers. Every one of
them now raises `function public.is_business_member(uuid) does not exist` instead
of evaluating membership. That is fail-closed rather than fail-open — requests
are denied, not permitted — but it is a **partial apply of a security migration**,
which is the one outcome that must not occur.

The plan must therefore be applied with per-file atomicity, and no plan member may
be a security migration that can fail after its first committed statement.

## What this changes

- `zz_rpc_role_authorization_closure.sql` and `zz_rpc_tenant_guards_closure.sql`
  must be evaluated for the set. `is_business_member` and the SQL-function guards
  come from there, and the set cannot converge without them or an equivalent.
- The closure must not be admitted while it redefines a live authorization
  helper in terms of a function the target lacks. Either the helper is created
  first, by a reviewed migration, or the closure is not part of this release.
- A replacement `is_business_member` must be **semantically at least as strict**
  as production's `assert_business_access`: active direct membership via `staff`.
  The repository version additionally authorizes server-side sessions with no JWT
  `sub` by design (cron, triggers, service role). That relaxation must be a
  deliberate, reviewed decision, not a side effect of satisfying a dependency.
- The rehearsal must assert **atomicity**, not only exit status: after a failed
  file, the authorization helpers must be byte-identical to their pre-apply state.

### Atomicity, checked rather than assumed

`scripts/check_apply_atomicity.py` makes the apply path's invariant enforceable.
It flags two things:

- **Blocking** — a failable statement after an in-file `COMMIT` (that statement
  runs outside the wrapping transaction), and any statement that cannot run in a
  transaction at all (`CREATE INDEX CONCURRENTLY`, `VACUUM`, `ALTER TYPE ... ADD
  VALUE`, `CREATE/DROP DATABASE`, `ALTER SYSTEM`).
- **Advisory** — trailing `BEGIN;`/`COMMIT;` with nothing after it. This is
  behaviour-neutral under `--single-transaction` (psql warns and proceeds), and
  `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` has exactly that shape.
  Removing it would change a reviewed migration's pinned sha256, so it is reported
  and not failed.

Scanning all 494 migrations: **0 blocking, 18 advisory**, every advisory a trailing
`BEGIN;`/`COMMIT;`. The checker is wired into `test_convergence_guards.sh` with two
negative controls — one asserting it detects a statement after an in-file COMMIT,
one asserting it does not flag a plpgsql `END;` inside a dollar-quoted body, which
was a 30-finding false positive in the first cut.

Verified on the reviewed set after the change: **40/40 convergence guards**, 8/8
verifier negatives, reviewed-set coverage OK, 6/6 self-sufficiency tests.

## Status

Decision remains **NO-GO**. Both findings are independent of the 132-object and
7-of-30 counts and are reproduced directly. No production write was performed.

---

# Part 5 — PR #604 rehearsal, and a correction to Part 4

Date: 2026-10-22. Scope: rehearse the owner-prepared PR #604 strict tenant
authorization repair against a production replica, and re-verify the Part 4
payment-path conclusion. No production write was performed.

## 5.1 The test adapter in PR #604 did not parse

`tests/database/32_tenant_rpc_authorization.sql` used a lone `$` as the
dollar-quote delimiter for its adapter function (`AS $` … `END $;`). The file
failed to parse at line 73, so **none** of its 26 assertions executed. Every
assertion in that file is a negative control for the authorization boundary, so
the suite reported nothing while appearing to be wired in. Repaired to `AS $$`
… `END $$;`; the file now parses and all 26 assertions execute and pass.

This is the same class as the Part 4 atomicity finding: a check that cannot fail
is not a check.

## 5.2 Part 4 correction — the replica did not carry production privileges

Part 4 reported that the strict helper broke the payment path. **That conclusion
was wrong.** The replicas were built from `pg_dump` output that omitted all ACL
statements, so every function reverted to the PostgreSQL default of `EXECUTE` to
`PUBLIC`. Measured against production's real catalog, the replica over-granted
`authenticated` EXECUTE on **250 functions** and made **68** functions match the
closure's body-injection predicate where production matches only **2**.

The closure's injection predicate keys on
`has_function_privilege('authenticated', p.oid, 'EXECUTE')`. Because the replica
granted that privilege to everything, the pass injected a membership guard into
payment, invoice and webhook internals that production does **not** grant to
`authenticated` and therefore does **not** guard.

After rebuilding the replica with production's real ACL layer (generated from
`pg_proc.proacl` via `has_function_privilege`), the grant mismatches are **0** and
the injection targets are **identical** to production (**2**: `attribution_revenue`
and `record_discovery_observation`). On that faithful replica the payment path
works: a payment insert succeeds, and the strict helper is installed with the 8
SQL-language RPCs revoked.

**Lesson for the release package:** a schema-only dump is not a
production-equivalent database. Any rehearsal of a privilege-sensitive migration
must carry `pg_dump` ACL output or an equivalent privilege layer, and the rehearsal
must assert that the candidate's own selection predicates return the same set on
the replica as on production *before* applying it.

## 5.3 New finding — invoice-to-ledger posting fails in production

Independent of PR #604, and reproduced on the unmodified production replica:

`public.get_current_staff()` is declared
`RETURNS TABLE(id uuid, business_id uuid, role text)` — it has **no `user_id`
column**. Three finance functions select one from it:

- `avenize_post_journal_entry`
- `avenize_close_fiscal_period`
- `avenize_reconcile_bank_account`

each via `(select user_id from public.get_current_staff() limit 1)`.

`post_invoice_to_ledger` is an `AFTER INSERT OR UPDATE OF status` trigger on
`invoices` (`tgenabled = O`, enabled). Issuing an invoice with `status = 'sent'`
therefore raises `42703 column "user_id" does not exist` and **the invoice is not
created**. Confirmed present in production's live catalog, not a replica artifact.
The full 494-migration chain does not repair it; the function is not redefined with
`user_id` by any migration, and the reviewed set does not contain the function at
all. This is a launch-blocking P0 for finance/invoicing.

## 5.4 PR #604 assessment

Design is sound and the diff is minimal:

- The helper is semantically identical to production's `assert_business_access(uuid)`:
  same `auth.uid() IS NULL` rejection, same active-`staff` membership rule, same
  `42501` codes. Production already rejects a null JWT, so the strict variant
  matches live semantics rather than changing them.
- The 8 SQL-language SECURITY DEFINER RPCs are revoked from `authenticated`. In
  production all 8 already have `authenticated` EXECUTE = false, so the revoke
  changes nothing live. `recommendation_effectiveness` is called by
  `src/lib/businessOS.ts`, but that call is already denied in production and goes
  through `rpcGuarded`, which tolerates the error.
- `tests/test_strict_tenant_rpc_closure.py` passes (run via `unittest`; no pytest
  installed).

Blocking issue: the change re-writes
`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`, so its pinned
`migration_sha256` in `supabase/contract/convergence_plan.approved.json` no longer
matches. `validate_convergence_plan.py` fails closed with exit **8**
(`approved bfe0d0893f31… got 30bca937bc86…`), and the convergence guard suite drops
to **34 passed / 7 failed**. This is the fail-closed behaviour working as designed:
the reviewed set must be re-approved and re-pinned before the change can be applied.
`apply_convergence_plan.sh` refuses to proceed while the hash is stale.

## 5.5 Status

Decision remains **NO-GO**. New blocker: the production invoice-to-ledger failure
(5.3). PR #604 is not mergeable until the approved plan is re-pinned (5.4). The
Part 4 payment-path claim is withdrawn and corrected (5.2).
