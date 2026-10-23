# Pre-Ads Payment Readiness — Certification Status (2026-10-22)

**Decision: NO-GO for paid ads. Three of four owner authorizations still pending.**
No paid advertising until the single real-money payment test passes.

## Candidate identity

| Field | Value |
|---|---|
| Branch | `reconcile/pre-ads-final-certification` |
| Verified commit | `71537ec8` (all gates below ran at this SHA) |
| Branch head | `origin/reconcile/pre-ads-final-certification` — see PR #594 |
| Verified tree | `ec9ac96c2b64daec68b3e7b048982f35a039efba` |
| Migrations | 493 |
| Migration inventory sha256 | `3f625e8a88f807e04cd7f2d856d3e7113ad6e8a415423650f881fa92bb8ec325` |
| Lineage | `release/pre-ads-final-certification` @ `a31bba7b`, 71 commits ahead of PR #591 |
| Pull request | #594 (open, draft) |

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

## Verification evidence (verified commit `71537ec8`)

Commits after `71537ec8` on this branch touch documentation only, so the evidence
below applies unchanged to the branch head. The authoritative SHA is the branch
head recorded on PR #594.

| Gate | Result |
|---|---|
| Migrations from empty DB | 493/493 clean |
| Database suites | 61 passed / 0 failed |
| Unit tests | 1659 passed |
| Governance | 100% — RELEASE APPROVED (P0=0, P1=0) |
| Local CI | **29 gates PASS, 0 BLOCKED** (database gate executed — see below) |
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
