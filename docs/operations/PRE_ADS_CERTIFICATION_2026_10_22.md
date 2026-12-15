# Pre-Ads Payment Readiness — Certification Status (2026-10-22)

**Decision: NO-GO for paid ads. All four owner authorizations still pending.**
No paid advertising until the single real-money payment test passes.

> **UPDATE 2026-10-23 — the decision is no longer "owner-gated only".**
> A catalog-level probe of production found **132 missing objects**, not the 18
> the REST probe reported, and applying the reviewed set to a production replica
> **aborts 28 of 75 migrations**. Production holds a partial, unrecorded apply
> and does not converge. A real payment would fail by construction. See
> "Live production reconciliation (2026-10-23)" below before reading the rest of
> this document: the sections that follow describe an earlier, understated
> picture of production.

Engineering prerequisites are satisfied locally: the candidate is green (37
convergence guards), 494/494 migrations apply cleanly on a fresh database, and
the fail-open verifiers are closed. What remains is a convergence plan that
models production's actual state.

## Live production reconciliation (2026-10-23)

Full detail in `docs/operations/CANDIDATE_RECONCILIATION_2026-10-22.md` and in
the new `scripts/verify_production_contract_db.py`. Summary:

1. **The REST probe cannot see RLS-denied objects.** `table_exists()` treats any
   non-404 status as "present", so an RLS-locked table answers 401 and is
   reported as existing. Measured: `security_audit_log` and `audit_logs` both
   answer 401; only the second exists. The `frontend_referenced=False` filter
   then removed `security_audit_log` from the sweep. Absence was invisible twice.
2. **A catalog probe gives the true number: 132 missing** (88 functions, 43
   tables, 1 view), 5 signature drifts. Validated by a control that reports
   0 missing / 0 drift on a full-chain database before being trusted.
3. **Not a privilege artifact.** Connected as `postgres` (owner), so
   `information_schema` is unfiltered, and `pg_class` confirms independently.
4. **Production is a partial, unrecorded apply.** It has `company_home_blocks`
   (created only by `023`) while `023` is unrecorded; 480 of 494 migrations are
   recorded, with `023 037 038 039 040 045 046 056 060 078 109 111 998 999` all
   at zero.
5. **The reviewed set aborts 28 of 75 on a production replica.** Causes verified
   directly against production, e.g. `023` aborts on
   `relation "company_home_blocks" already exists` (production has it) and `029`
   on `column "description" of "feature_flags" does not exist` (production
   lacks it). Re-applying leniently still leaves 51 objects missing.
6. **Payment consequence:** `settle_verified_paystack_payment` does not exist in
   production, so a verified charge would not settle. The real-payment test
   would consume a live charge only to fail.

## Candidate identity

| Field | Value |
|---|---|
| Branch | `reconcile/pre-ads-final-certification` |
| Verified commit | `29625029` (all gates below ran at this SHA) |
| Verified tree | `0c0e83c3ae62c7349e97156e7b72ed94ca8f93a6` |
| Prior verified commit | `7ad17414` (tree `ec9ac96c…`) — superseded by the catalog probe and the merge |
| Branch head | `origin/reconcile/pre-ads-final-certification` — see PR #594 |
| Migrations | 494 |
| Lineage | `release/pre-ads-final-certification` @ `a31bba7b`, 71 commits ahead of PR #591 |
| Pull request | #594 (open, draft) |

Gate counts on this head: **37/37 convergence guards**, 494/494 migrations apply
cleanly on a fresh database, catalog probe controlled at 0 missing / 0 drift,
reviewed-set coverage checker OK, 8/8 verifier negatives. The reviewed
convergence set is **not** among the passing results — it aborts 7 of 30 against a
production replica.

`release/pre-ads-final-certification` was chosen as the base because it is newer
and more complete than both `fix/org-unit-write-boundary-convergence` (`b33e87d7`)
and PR #591's `integrate/pre-ads-closure` (`889a8808`). PR #591's integration work
is an ancestor, so nothing there is lost. `main`-based branches are 524 commits
behind and lack the payment suites, the DOMPurify fix and the `998` closure.

## Defects fixed on the candidate

### 1. Public booking surface leaked every tenant's data to anonymous callers (P0)

`043_signatures_appointments_schema.sql` shipped the public booking reads as RLS
predicates that hold for **every** role, and `20260822000000` then granted `anon`
SELECT on the tables they cover. Neither predicate can identify a caller, so
`SET ROLE anon` read every tenant's rows.

Reproduced before the fix: `SET ROLE anon; SELECT count(*) FROM appointments`
returned rows from **2 appointments across 2 distinct businesses**.

Fixed by two `SECURITY DEFINER` RPCs scoped to the business being booked
(`get_public_booking_context`, `get_public_booking_availability`), dropping the
cross-tenant policies, and revoking every `anon` table privilege on the booking
surface **per verb** — including `TRUNCATE` and `REFERENCES`, which row level
security does not govern.

Independent confirmation: `scripts/security/audit-public-surface.mjs` fails on the
release base (`services:SELECT: anonymous privilege has not been explicitly
revoked`) and passes with this fix.

### 1b. A stale overload would have broken public booking on deploy (P0, found by reconciliation)

Reconciling **every** ref in the repository — not only the three branches named in
the directive — surfaced a second, divergent implementation of the same repair on
`security/hardening-mfa-cicd-storage`. It defines:

```sql
get_public_booking_availability(text, timestamptz, timestamptz, uuid)  -- p_staff_id DEFAULT NULL
```

This candidate defines the **three-argument** form, which is what the contract
registers and what `PublicAppointments.tsx` calls. If the four-argument overload is
already present in production, creating the three-argument version leaves two
candidates for the frontend's call, and PostgreSQL refuses to choose:

```
ERROR: function public.get_public_booking_availability(unknown,
       timestamp with time zone, timestamp with time zone) is not unique
```

`create or replace` cannot repair this, because it only replaces a function with
an identical argument list and the two differ in arity. The public booking page
would fail for **every visitor** — a customer-journey outage introduced by the
repair itself. This is precisely the CL-47 stale-overload class the directive
names.

Reproduced on a live database, then closed by retiring every overload of that name
whose identity arguments are not the registered signature. The migration was also
made idempotent: `services_authenticated_select` was created without a matching
`drop`, so re-running the file as an emergency patch aborted partway through the
revokes.

Spec 49 now injects the stale overload, re-applies the real migration through
`\ir`, and asserts the three-argument call resolves. **Negative control executed:**
with the retirement step removed the assertion fails
(`FAIL: the migration left 2 availability overloads`); with it, all ten checks pass.

Note on why this matters for Action 2: the drift report must include
`pg_proc` signatures for this name. A name-only probe would miss the overload and
the deploy would break the booking page.

### 2. Account-deletion scheduler could never authenticate (P1)

`20260929102500` scheduled a `pg_net` POST with `Authorization: Bearer <raw secret>`,
which is not a valid JWT, so every invocation was rejected with 401 and **no account
deletion was ever processed**. The raw secret also travelled in a queued header on a
table with row security disabled and `SELECT` granted to `PUBLIC`.

Fixed with a dedicated Vault secret in `x-cron-secret`, validated by
`account_deletion_cron_authorized()` — the same pattern the working Paystack
reconcile schedule uses. The authorization RPC is revoked from client roles in a
file that sorts after `998`'s blanket `GRANT`, which would otherwise reverse it.

### 3. Browser-storage gate red, with no local counterpart (P2)

`audit-browser-storage.mjs` runs in `avenize-chain-verification.yml` but had no
local gate, so a local green covered strictly less than CI on that check. Two
findings were false positives (`cookie` matched `cookie_consent`, the GDPR consent
record, which holds no credential; narrowed to `cookie(?!_consent)`). One was real
dead state: `Onboarding.tsx` read `avenize_oauth_pending`, which nothing writes —
`AuthCallback` copies the provider name into user metadata, read first, and
`lib/attribution.ts` purges the key on module load. Both audits now run locally.

## Verification evidence (verified commit `7ad17414`)

Commits after `71537ec8` on this branch touch documentation only, so the evidence
below applies unchanged to the branch head. The authoritative SHA is the branch
head recorded on PR #594.

| Gate | Result |
|---|---|
| Migrations from empty DB | 493/493 clean |
| Database suites | 61 passed / 0 failed |
| Unit tests | 1659 passed |
| Governance | 100% — RELEASE APPROVED (P0=0, P1=0) |
| Local CI | **29 gates PASS, 0 FAIL, 0 BLOCKED** at `7ad17414` (database gate executed) |
| Contract fail-closed suite | 12 tests pass; negative controls executed |
| Production-derived rehearsal | **PASS** — 23/23 reviewed migrations applied, all drift recovered |
| UX/Playwright | 42 passed, 34 skipped (auth-dependent, no Supabase env in sandbox) |
| Pricing constitution | HOLDS |
| Payment entrypoint audit | passed |
| Public-surface audit | passes here, fails on base |

Both new database suites carry a **negative control that was executed**: with the
privilege restored the suite fails (`FAIL: anon still holds privileges:
appointments:SELECT`), and with the fix it passes. Evidence under
`.artifacts/local-ci/`.

### Database gate closed — local CI is now fully green

The database gate was previously BLOCKED because this sandbox had lost both
Docker and the Postgres client after a reset. Both were restored (PostgreSQL 17
and the Docker daemon), so the gate now executes for real:

```
PASS   ci_shim
PASS   migrations apply
PASS   db:all-suites-isolated
PASS   db:24_sso_provider_lookup_return
...
RESULT: PASS — every executed gate passed.   (29 PASS, 0 BLOCKED)
suites: 61 passed | 0 failed | 4 skipped
```

`migrations apply` passing is the strongest statement available about the
candidate: all 493 migrations apply cleanly, in order, on a fresh database.

### The P0 leak was reproduced, then closed, in a rehearsal

Rather than trusting the repair, the vulnerability was reproduced end to end on
a database whose chain stops immediately before the fix file — the state
production is in:

1. Two tenants seeded with services and appointments.
2. As `anon` with no authentication, `select count(*) from public.appointments`
   returned rows from **both** businesses, including tenant B's private service
   name and appointment notes.
3. Applying **only** the repair file closed it: `permission denied for table
   appointments`, and `anon` holds **zero** table privileges on the booking
   surface.
4. Spec 49 then passed all eight checks on the patched database, including the
   functional positives: an anonymous visitor still retrieves the named tenant's
   booking context and completes a booking through the scoped RPC
   (`APT-8F0717AC`), while remaining unable to enumerate any table.

### Read-only inspection tooling is ready and verified

`docs/operations/emergency/` holds the deployable artefacts. The restricted role
`avenize_readonly_inspection` carries `default_transaction_read_only = on` on the
role itself and `NOBYPASSRLS`. Verified against a live database: all six direct
writes are refused, and a write through the `SECURITY DEFINER` booking RPC is
refused too, while reads and aggregate exposure counts succeed. The probes were
run against both a vulnerable and a repaired database, so the negative control
shows the leak is actually detected rather than assumed.

## Payment readiness verified without a charge

- Pricing is server-derived: `subscription-management` reads `plan_price_cents`
  (never a client amount), adds 7.5% VAT for NGN, and rejects a Paystack plan whose
  `amount_cents` disagrees with Avenize pricing (409).
- Cheapest live path: **starter monthly = NGN 15,000 + 7.5% VAT = NGN 16,125.**
- Callback route is `/app/subscription?reference=…`, which exists as a guarded route.
- The webhook verifies `x-paystack-signature` before any work, then independently
  re-verifies the transaction with Paystack.
- Duplicate delivery is idempotent: a processed `event_id` returns `duplicate`, and
  `settle_verified_paystack_payment` returns `already_settled` on replay.
- Settlement RPCs (`settle_verified_paystack_payment`,
  `settle_verified_paddle_subscription`) are `service_role`-only.
- A provider-confirmed failure can never activate an entitlement, and a successful
  ledger row can never be downgraded.
- `get_effective_business_entitlement` is fail-closed on `auth.uid()` membership.

## CI is red for an account-level reason, not a code reason

All 38 runs on this branch fail with `steps=0` in ~2–5 s — **before runner
allocation**. This is the standing outage already documented in `AGENTS.md`
(`docs/operations/CI_RUNNER_OUTAGE.md`): 500+ consecutive failures and 0 successes
since 2026-09-09, including on `main` and on a stock `dependency-review` job. It
cannot be fixed from the codebase. Local CI is the repo-designed substitute and is
green above.

## Residual findings from the full-ref reconciliation

Every ref in the repository was scanned, not only the three branches the directive
names. 336 branches carry at least one migration this candidate does not. The
large majority are superseded variants of the same work under different filenames
(for example `20260909223000_production_rpc_surface_hardening.sql` exists on three
branches that were abandoned in favour of the integrated chain). Two are worth
recording.

### Closed: the stale availability overload (see 1b)

`security/hardening-mfa-cicd-storage` carries a second implementation of the same
public-booking repair, with a four-argument availability RPC. This was a live
outage risk and is now handled by the migration's overload retirement and asserted
by spec 49.

### Open, not launch-blocking: `accept_portal_invitation` lacks a token guard

`security/production-hardening` hardens this function with a minimum token length
and an `expires_at > now()` check. The candidate's definition
(`016_customer_portal.sql:190`) has neither, and it is reachable by `anon`
(verified live: `has_function_privilege('anon', ...) = true`).

Assessed as defence in depth rather than a launch blocker: the tokens are 256-bit
`gen_random_bytes(32)` hex, so they cannot be guessed or enumerated, and
`portal_invitations` carries no `expires_at` column in this chain, so the expiry
half of the divergent version does not apply as written. The missing guard would
matter only if token entropy were ever weakened.

Recommendation: fix in the post-ads hardening pass rather than widening this
change set. Recorded here so it is not lost.

## PR #593 reconciled: its 8/23 failures do not reproduce on this candidate

PR #593 reported that 8 of 23 convergence migrations failed on a
production-equivalent rehearsal, naming three root causes: `teams.code`,
`staff.functional_role_id`, and `security_audit_log` vs `audit_logs`. That branch
is CLOSED and its head is unreachable, so the claim was re-derived from the
current candidate rather than trusted.

**Content reconciliation (branch `release/pre-ads-final-certification` vs this
candidate):** 0 migrations and 0 scripts are missing from the candidate. Four
files differ, and in every case the candidate is strictly ahead:

| File | PR #593 | Candidate |
|---|---|---|
| `scripts/security/audit-browser-storage.mjs` | no `cookie_consent` exemption | exemption present |
| `scripts/validate_convergence_plan.py` | 7 closure migrations | 9, incl. public-booking + account-deletion closures |
| `scripts/verify-production.sh` | column drift conflated with inconclusive probe | the two are reported separately |
| `scripts/rehearse_convergence_from_live.sh` | (equivalent) | production-derived, not a fixed drift shape |

No PR #593 repair was overwritten.

**Production-derived rehearsal, re-run on this candidate.** The drift reports
were reconstructed from the reviewed plan (target
`kgsgqvatyleetyquffya.supabase.co`), a fresh `postgres:15` container was
bootstrapped with `tests/database/ci_shim.sql`, and the full chain applied:

- `493/493 migrations apply cleanly` on a fresh database.
- The rehearsal recreates production's recorded drift (15 missing objects, 1
  signature drift, 16 column drifts, plus the stale zero-arg `demand_funnel` and
  the `record_financial_audit(p_action)` upgrade hazard), asserts the drift
  exists, then applies **only** the 23-migration reviewed set.
- Result: **REHEARSAL PASS** — 23/23 applied without abort, all 15 missing
  objects and 16 drifted columns recovered, both upgrade hazards resolved
  (`record_financial_audit` now `p_event_type`, `save_meeting_decision` 4-arg
  present).

**The three named root causes are present and correct on the candidate:**
`teams.code` exists, `staff.functional_role_id` exists, and both `audit_logs`
and `security_audit_log` exist. The 8/23 failure does not reproduce.

The earlier failure is consistent with a rehearsal that modelled a *stale* drift
shape. `rehearse_convergence_from_live.sh` derives its baseline from the current
committed reports precisely so the plan that will actually be applied is the one
rehearsed.

## Fail-open contract verifier — closed (verdict and write)

`scripts/verify_production_contract.py` computed its verdict from `missing +
drift` only. `results["unknown"]` appeared in no exit condition, so a sweep that
classified nothing — every object UNREACHABLE, e.g. a key the endpoint refuses —
printed `CONTRACT HOLDS`. That is how a green contract gate coexisted with
objects absent from production.

The tracked `verification_report.json` demonstrated the condition: target
`example.supabase.co`, `ok=0`, `unknown=558`. It is untracked, so no committed
evidence was destroyed, but the gate could not have detected the difference.

Closed in two layers:

1. **Verdict** — unclassified objects block the verdict. `--allow-unreachable`
   is the explicit, recorded opt-out. (Added upstream in `d35af59e`; equivalent
   in intent to the fix developed here.)
2. **Write guard** — the report is not written over a real one when the probe
   classified a minority of its targets. `verification_report.json` is a
   committed input to `plan_migration_convergence.py`, so a false-clean written
   to disk would shrink the convergence plan on the next run. Mirrors the guard
   already present in `verify_production_columns.py`.

Twelve tests in `tests/test_contract_verdict_fail_closed.py`, driving the real
verdict and write-guard paths with only the network probes stubbed. Negative
controls executed: restoring the `missing + drift`-only expression fails the
verdict tests, and disabling the write guard fails the guard tests.

**Cross-check against the chain.** Comparing the 1207 non-bucket contract objects
against the fully-migrated chain, 1206 resolve; the one exception is
`track_event`, which no migration defines. That object is genuinely absent from
the contract, not a false-clean — a distinction the old fail-open verdict could
not draw.

## Convergence apply blocker — cleared (was hard-blocking)

The committed convergence plan was **stale**: generated before six security
repairs existed. `validate_convergence_plan.py` refused it (exit 11, naming the
omitted repairs) and `apply_convergence_plan.sh` exited before touching the
database. Nothing would have been applied — correct fail-closed behaviour, but a
hard blocker: the convergence path could not run at all.

Regenerated from the reconstructed production drift reports. The reviewed set
goes **23 → 29 migrations**, a strict superset (6 added, 0 removed):

| Added migration | What it repairs |
|---|---|
| `zzzz…_function_privilege_closure.sql` | privileged function exposure |
| `zzzz…_payment_entitlement_schema_closure.sql` | payment entitlement schema |
| `zzzz…_create_audit_event_not_null_closure.sql` | audit-event nullability |
| `zzzz…_public_booking_tenant_isolation.sql` | **the P0 cross-tenant booking leak** |
| `zzzz…_account_deletion_cron_auth_rpc_closure.sql` | deletion-scheduler RPC auth |
| `20261022090000_account_deletion_scheduler_auth_repair.sql` | deletion-scheduler auth |

Re-approved with per-migration sha256. `validate_convergence_plan.py` now exits 0;
`check_convergence_order_dependencies.py` reports no unguarded ALTER-before-CREATE
dependency across the 29.

**Two harness fixtures had to be repaired as a consequence.** They asserted the
committed plan is rejected as stale, and passed only because it *was* stale. Once
regenerated they stopped exercising anything — the validator returned 0 where the
harness expected 11. They now build an explicit stale fixture (a valid plan with
one repair removed from plan and snapshot together). That is the better test: it
no longer depends on an unrelated property of the repository. Negative control
executed (valid → rc=0, stale → rc=11). Guards: 32 passed, 0 failed.

### The ordering preflight's "must pre-exist" line is an assumption, not a check

`check_convergence_order_dependencies.py` prints, for columns the set alters but
does not create, "created outside the set — must pre-exist". That is an
*assumption*: the script has no database connection and cannot verify it. The
rehearsal falsifies it for `teams.code` and `staff.functional_role_id` — each
altered by a reviewed migration, each created only by `039_operations_backbone.sql`
and `027_functional_roles.sql`, both outside the set.

This is safe **for this set**: the apply set itself has 0 such columns (the 12
reported are whole-chain only), so nothing in the reviewed set depends on the
assumption. It remains a real gap for the whole-chain path, and is recorded as a
post-ads hardening item: the preflight should verify against the target's
`information_schema` when a connection is available, and refuse rather than
assume.

## Owner authorization still required

1. **GitHub Actions billing** — confirm the spending limit is not $0 and the quota
   is not exhausted; confirm Actions is enabled at account level. Without this, CI
   cannot produce independent evidence.
2. **Production read-only inspection** — approve a restricted, read-only probe of
   the live Supabase project, using a separate restricted credential supplied by
   secret injection. Read-only access is not permission to run migrations.
3. **Production deployment** — approve the exact migration set, backup reference,
   maintenance window and rollback plan. Separate approval from (2).
4. **Final real payment** — approve one specific amount, plan, test account and
   payment method. Recommended: starter monthly, NGN 16,125 total, on a dedicated
   controlled account. This is the last test, not an early one.

No production DDL, DML, webhook replay, subscription change or entitlement change
has been performed or is authorized by this report.

---

# Direct production inspection — correction to the rehearsal's baseline (2026-10-23)

Direct read-only metadata inspection of `kgsgqvatyleetyquffya` (PostgreSQL
**17.6**; the rehearsal used 15) and an independent REST probe disagree with one
statement above.

## `security_audit_log` does NOT exist in production

    GET  /rest/v1/security_audit_log -> 404   (absent from the schema cache)
    HEAD /rest/v1/security_audit_log -> 404
    GET  /rest/v1/staff              -> 401   (present, RLS-denied)

The 401/404 pair is the discriminator: `staff` exists and is RLS-denied;
`security_audit_log` is not in the schema cache at all. Direct catalog
inspection independently reports the same.

**Why the rehearsal disagreed.** The rehearsal asserts the table exists because
it starts from the FULL chain and then removes objects. A full-chain database
creates the table via `999_security_fixes.sql` / `zzz_auth_protocol_repair.sql`,
so the assertion is true *of the rehearsal's database* and false of production.
A rehearsal that models a superset of production cannot detect an object
production is missing. That is the same class of error as the earlier
stale-drift-shape failure described above, in the opposite direction.

**Consequence the rehearsal could not see:** the reviewed set could not apply.
`zzzc_my_security_events.sql` (in the set) declares a SQL-language function whose
body reads the table, and Postgres validates a SQL body at CREATE time. Measured
on postgres:17 with the production shape (full chain, then the table dropped):

    28 applied / 1 failed   ->  ERROR: relation "public.security_audit_log" does not exist
    30 applied / 0 failed   ->  with zzzb_security_audit_log_bootstrap.sql in the set

## Why no gate caught it

`security_audit_log` IS in the contract manifest, but with
`frontend_referenced: false`. `verify_production_contract.py` probes contract
objects that the frontend references, so this table was never probed. The
order-dependency preflight compares COLUMN dependencies within the set and never
asks whether a table exists at all. A backend-only table that no frontend query
names fell between the two gates, and its absence stopped the apply.

## Live consequence today

`log_security_event` exists in production and inserts into the missing table with
no exception guard. `Login.tsx` and `Signup.tsx` call it fire-and-forget, so every
call raises and every failure is swallowed: no security event is recorded and
nothing surfaces the loss. The failed-login audit trail is silently absent, and
the rate-limit path (`check_auth_rate_limit` / `record_auth_failure`) shares the
missing table.

## What changed

- `zzzb_security_audit_log_bootstrap.sql` creates the table and applies its
  lockdown in one file. The lockdown must ship with the creation: the table holds
  pre-auth failed-login addresses, and migration 998 blanket-grants
  SELECT/INSERT/UPDATE/DELETE to `authenticated`, so a freshly created table
  would be client-readable. No client policy is added — a pre-auth event cannot
  be scoped to an owner who is not yet known.
- `scripts/check_reviewed_set_table_coverage.py` closes the gap as a blocking P1
  (`supabase.reviewed_set.table_coverage`). It inspects SQL-language bodies only
  (plpgsql resolves names at execution) and requires every table they read to be
  created in the set or named in a reviewed `PRESENT_EXTERNALLY` allowlist.
  Negative-tested: removing the bootstrap makes it exit 1 naming the exact
  dependency.
- The reviewed set is 30 migrations; the approved plan is regenerated.

## Effect on the release decision

Unchanged and still **NO-GO**. This finding makes the apply set correct rather
than making the product ready. The production contract remains broken
(529 ok / 18 missing / 1 drift / 10 unknown) and no production write has been
performed or authorized.

