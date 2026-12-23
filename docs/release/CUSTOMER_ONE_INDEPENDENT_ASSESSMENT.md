# Customer One — Independent Release Assessment

Date: 2026-12-22
Assessor role: Session 10 — Core modules, cross-platform integration and
independent QA.
Subject: the Customer One release (the first paying-customer milestone).

---

## 1. Independence statement (read this before the findings)

This session wrote code. It therefore **cannot certify its own changes**, and it
does not. Findings are separated into three classes, and only class A is offered
as validation:

| Class | What it is | Status in this document |
| --- | --- | --- |
| **A. Independently measured** | Behaviour observed by driving the running system (a real database, a real browser, a real production host) against a claim someone else made | **Admissible as evidence** |
| **B. Self-implemented, verified** | A defect this session found and fixed, then re-measured | Verified by its author. **Not** independent validation |
| **C. Imported** | Evidence produced by another session or another tool (CI runs, prior session logs) | Cited only where it is a measurement, and marked with its source |

Nothing in this document is a green verdict for class B. Section 6 states what an
independent validator must re-run, and section 7 states what this session
deliberately did **not** claim.

Two specific prohibitions were honoured:

- No other session's implementation evidence was reused as proof. Where a prior
  session's number appears, it appears as a *comparison target*, and this session
  re-measured the current value.
- No self-implemented fix is described as "independently validated".

---

## 2. Verdict

**NOT CERTIFIED for the Customer One release.**

One release-blocking defect (R1) makes the deployed product unusable for a
customer: production is serving a build that is not connected to any database.
Everything else measured here is healthy.

| # | Severity | Finding | Owner action |
| --- | --- | --- | --- |
| R1 | **Blocker** | Production bundle has no backend configured (`placeholder.supabase.co`) — sign-in and every write fail | Set build-time `VITE_SUPABASE_URL` + `VITE_SUPABASE_ANON_KEY` for the production build, redeploy through the guarded script |
| R2 | Major | Cross-module connectivity defects: 6 fixed, verified, **awaiting independent validation** | Re-run the journey suite (§6) |
| R3 | Major | Browser-level cross-module journeys not exercised (no seeded account in this environment) | Run the authenticated journey script against a seeded account |
| R4 | Minor | CSP blocks Cloudflare's injected analytics beacon | Add `static.cloudflareinsights.com` to `script-src` / `connect-src`, or disable the injection |
| R5 | Minor | PWA icons are SVG-only; raster-less install prompts may not appear in older Edge | Accepted design decision, recorded, not changed |
| R6 | Observation | Two `cashflow`-family tables plus `transactions` remain as legacy shapes | Data-migration work, tracked |
| R7 | Major | CRM tenant/ownership enforcement (external review finding **V-1**): the class was reproduced on the shipping schema and closed locally; the reviewed patch itself is **not in this tree** | Apply the migration chain, then re-review that patch against this tree |
| R8 | Blocker (closed in the tree, unapplied) | The public lead capture form could never succeed: it wrote to `leads` as `anon`, and `anon` holds no INSERT on that table (measured `42501`). Every visitor submission failed, honestly but permanently | Apply `20261222200000_public_lead_intake.sql`, then submit the public form as a visitor (journey J14) |
| R9 | Major (closed in the tree) | The operator could not hand the customer their quote. The portal keys off `quotes.access_token`, the token was already in the client payload, and no screen rendered it, so the acceptance hop was unreachable from the product | Send a quote on a lead, copy the customer link, accept it (journey J6 → J8) |
| R10 | Minor (closed in the tree) | Refused transitions were silent on both sides: `transition_demand` returning false left the operator's row unchanged with no message, and `respond_to_quote` returning false left the customer's Accept button doing nothing | Send an already-sent quote; answer an already-answered link (journey J6/J9) |

---

## 3. R1 — Production cannot reach a database (class A, measured)

### What was measured

```
curl -sSL https://app.avenize.com/ | grep -oE 'assets/[A-Za-z0-9_.-]+\.js'
  -> assets/supabase-iBja0FpV.js

curl -sSL https://app.avenize.com/assets/supabase-iBja0FpV.js | grep -oE 'https://[a-z0-9]+\.supabase\.co'
  -> https://placeholder.supabase.co
```

A real Chromium session against `https://app.avenize.com/login`:

```
status: 200
title: Avenize App | Business Operating System
visible: Avenize · Sign in to your workspace · Continue with Google · …
console: [Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY.
         The app will not connect. Copy .env.example to .env and fill it in.
```

The page renders correctly. It simply has no backend, so:

- email/password sign-in cannot succeed;
- OAuth cannot complete;
- nothing a customer creates is stored;
- the failure is reported to the user as an authentication error.

### Why the release gate did not stop it

The repository's own artifact guard rejects exactly this build:

```
$ npm run verify:cloudflare-build
FAIL: no Supabase project URL found — VITE_SUPABASE_URL was not set at build time
FAIL: no publishable/anon key found — VITE_SUPABASE_ANON_KEY was not set at build time
FAIL: bundle references the placeholder.supabase.co fallback 1 time(s)
The artifact is not deployable.
```

`npm run deploy:cloudflare` runs that guard between `build` and `wrangler
deploy`, and `.github/workflows/cloudflare-production.yml` additionally runs
`verify:deploy-env` with `REQUIRE_DEPLOY_ENV=1` before building. A publish
through either path could not have produced this artifact.

So the live bundle was published by a path that bypassed both guards — most
plausibly a Cloudflare Workers Builds Git integration, which builds from the
repository without the workflow's `VITE_*` secrets.

**Corroboration:** the deployed chunk hashes (`vendor-supabase-Bl13M3oS.js`,
`vendor-react-C9GTXQfR.js`) are identical to a local `npm run build` of the
current commit performed without environment variables. The live artifact is
that build.

### Why this is a defect and not an outage

The bundle is complete and the worker is serving it correctly; nothing errored.
The product is simply pointing at a host that does not exist. It will not heal on
its own, and no monitoring in the repository distinguishes "deployed" from
"deployed and able to reach its database".

### The gate that should have caught it, and now does (class B)

`scripts/verify-cloudflare-production.mjs` verified that production *answered*:
status codes, headers, the served robots.txt. It never looked at what the bundle
was configured to talk to, so it reported 31/31 green while every sign-in failed.

The live verifier now downloads the published shell, follows its `/assets/*.js`
references, and runs the same detector the artifact check uses
(`inspectSources` / `bundleProblems` in `scripts/lib/bundle-env.mjs`, refactored
out so both callers share one implementation). Measured against production today:

```
FAIL: Published bundle is configured (no Supabase project URL found — VITE_SUPABASE_URL
      was not set at build time; no publishable/anon key found — VITE_SUPABASE_ANON_KEY
      was not set at build time; the published bundle references placeholder.supabase.co
      — this deployment cannot reach a database)
Cloudflare production configuration: 38/39 checks passing
exit 1
```

Before this change the same run exited 0. Reachability is not capability, and the
gate now says so.

### What this session changed (class B)

`src/components/DeploymentNotConfigured.tsx` renders a blocking notice on the
sign-in and sign-up surfaces when `isSupabaseConfigured` is false, and both
handlers refuse before issuing a request with the message *"This deployment is
not configured to reach its database. Contact the operator."*

That does not fix R1 — only a correctly configured build does. It converts an
opaque "wrong password" into an actionable statement, so the next occurrence is
diagnosed in seconds. Locked by
`tests/frontend/lib/deploymentConfigSurface.test.tsx` (4 tests).

### Remediation (owner, needs credentials)

1. Set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` wherever production is
   built (Cloudflare dashboard → Workers Builds → build variables, **or** the
   `cloudflare-production.yml` secrets).
2. Redeploy with `npm run deploy:cloudflare` so `verify:cloudflare-build`
   enforces the artifact.
3. Confirm with the probe in §6 — the console line must be absent and the bundle
   must contain the real project URL.

---

## 4. R2 — Cross-module connectivity (class B, awaiting validation)

Six defects made modules behave as islands. Full reproduction and fix detail:
`docs/operations/MODULE_INTEGRATION_CLOSEOUT_2026-12-22.md`.

| Defect | Customer-visible effect |
| --- | --- |
| Projects wrote `jobs`, which no other module read | Dashboard project count 0; tasks could not attach to a project |
| 5 of 9 Projects board stages rejected by the schema | Moving a job to Approved/Invoiced/Paid failed |
| Dashboard counted finished projects as active | Inflated "Active Projects" forever |
| 5 automation triggers fired nothing; 17 event registrations pointed at a missing handler | Automations silently never ran |
| 2 automation actions reported success and did nothing | "Update deal"/"Notify" automations were no-ops with a green run |
| Cash Flow page read a table nothing wrote and a column that does not exist | The page was permanently empty; totals always 0 |

Evidence that these are fixed (class B — author's own verification):

- 13 journeys pass on a database built from the full 471-migration chain.
- The same suite fails immediately on a database built from the same commit
  without the fix.
- 12 pre-existing database suites still pass (no regressions).
- 10 frontend contract tests lock the vocabulary on both sides of each seam, and
  one of them was negative-tested (removing `paid` from the stage constraint
  fails it).

**What independent validation must confirm:** that the journeys pass on a
database this session did not build, and that the suite can still fail.

---

## 5. Class A measurements of the wider release

These were measured now, by this session, against the running system.

| Surface | Measurement | Result |
| --- | --- | --- |
| `https://app.avenize.com/` | HTTP status | 307 → 200 |
| `https://avenize.com/pricing/` | HTTP status | 200 |
| Cloudflare managed challenge on those paths | `cf-mitigated` header | **absent** (the blocker recorded in earlier sessions has cleared) |
| `/login` in Chromium | render + console | renders; **one** console error, the R1 configuration line |
| Accessibility (accessible name on every control) | `node scripts/check-accessible-button-names.mjs` | pass |
| Dead UI (handler-less buttons, discarded mutations) | `python3 scripts/check_dead_ui.py` | pass |
| Desktop + Mobile Safari UX suites | `npx playwright test tests/ux` | **84 passed**, both engines |
| Unit suite | `npx vitest run` | **1391 passed** |
| Production build | `npm run build` | success |
| Live production verifier | `VERIFY_CLOUDFLARE_LIVE=1 node scripts/verify-cloudflare-production.mjs` | **38/39, exit 1** — the one failure is R1 |
| Migration chain, empty database | 471 files, `ON_ERROR_STOP=1` | 471 applied, 0 failed |

---

## 6. Procedure for an independent validator

Run these against a checkout you did not produce, on a machine this session did
not touch. Each has an unambiguous pass condition.

```bash
# 1. Code and unit behaviour
npx tsc -b --force                       # exit 0
npx vitest run                           # 1391 passed

# 2. Database journeys (fresh PostgreSQL 15, empty database)
psql -f tests/database/ci_shim.sql
for f in $(ls supabase/migrations/*.sql | sort); do psql -v ON_ERROR_STOP=1 -f "$f"; done
psql -v ON_ERROR_STOP=1 -f tests/database/45_module_integration_acceptance.sql
# expect: ALL MODULE INTEGRATION ACCEPTANCE CHECKS PASSED

# 3. Negative control — the suite must be able to fail
#    rebuild the same database without
#    supabase/migrations/20261222170000_module_integration_closeout.sql
#    and re-run step 2. Expect a hard failure on the first journey.

# 4. Browser
npx playwright install chromium webkit
npx playwright test tests/ux --project=chromium --project="Mobile Safari"   # 84 passed

# 5. Production
curl -sSL https://app.avenize.com/ | grep -oE 'assets/index-[A-Za-z0-9_-]+\.js'
curl -sSL https://app.avenize.com/<that path> | grep -c 'placeholder.supabase.co'
# expect 0 after R1 is remediated
```

Then, and only then, an authenticated journey (sign up → onboarding →
create project → task on project → deal → automation fires → invoice paid →
cash flow shows the money) against a seeded account. That is R3 and it is the
last piece of acceptance this session could not run.

---

## 7. What this assessment does not claim

- It does not claim the release is ready. R1 blocks it.
- It does not claim the six integration fixes are correct because their author
  says so. §6 exists for that reason.
- It does not claim browser-level cross-module behaviour is proven; only the
  database-level journeys are (R3).
- It does not claim Windows-native acceptance: there is no native Windows
  target, and the Rust/GPUI assessment found no Rust or GPUI code in the
  repository (0 `.rs` files, 0 `Cargo.toml`, no `gpui` reference, Capacitor
  platforms limited to `android` and `ios`).
- It does not claim the Cloudflare CSP finding (R4) is fixed; it is recorded with
  its remediation.
- It does not treat "the page rendered" as evidence that a capability works.
  Every claim above names the operation performed and the row or response
  observed.

---

## 8. External review folded in — CRM foundation (V-1)

A reviewer supplied a **static** review of a candidate CRM foundation patch and
flagged tenant isolation / ownership enforcement (V-1) as blocking. It is
recorded here because this assessment must not ignore a blocking claim, and it
is explicitly **not** counted as independent validation of anything: the review
did not execute against PostgreSQL and did not reproduce its own steps, and the
patch it describes is not in this repository.

What was done instead of agreeing or disagreeing: the defect **classes** the
review named were tested against the CRM that actually ships. They were present,
and they are now closed.

* A deal could be created owned by, or re-pointed to, **another tenant's**
  staff; a deal/contact could link another tenant's contact/lead. Measured: the
  row persisted on the unpatched chain.
* Ownership could be handed to another person by **any** member, with no
  authority rule.
* `leads` carried `leads_public_insert WITH CHECK (true)` for
  `{anon, authenticated}`, so any signed-in user of any business could write a
  lead into any other business with any status or timestamp, which also makes
  every response-time and conversion number computed from those columns
  untrustworthy.

Remediation, evidence and the negative control are in
`docs/architecture/CRM_FOUNDATION_REVIEW_RESPONSE.md`. Summary of the measured
result: `tests/database/46_crm_tenant_ownership_acceptance.sql` fails on the
chain without the fix (A1: a cross-tenant owner persisted) and passes with it,
472/472 migrations apply on a fresh database, the new migration is idempotent,
and a baseline-database diff shows **0 regressions** across all database suites.

The verdict does not move: R1 is unchanged and still blocks certification.

**This is not a clean bill for tenant isolation.** The correction closes four
edges; the same defect class remains on **203 further** single-column foreign
keys (measured: 207 edges into tenant-scoped parents across 139 tables, 4
guarded), and two of them were measured exploitable on the patched chain — a
department headed by another tenant's staff (P1) and a task pointed at another
tenant's project (P2). Validation scope, the challenge matrix and the tiering are
in `docs/release/CRM_INTEGRITY_INDEPENDENT_VALIDATION_BRIEF.md`.

## 7. Session 10 addendum — what was verified, by whom, and what is still not independent

This addendum is **author-side evidence**. It extends the assessment; it does
not replace the independence the assessment depends on. Nothing below should be
read as the validator's verdict.

### The revenue journey, driven rather than read

`tests/database/48_lead_to_quote_acceptance_journey.sql` drives the whole chain
against a real PostgreSQL 15: anonymous intake, assignment, request, quote,
send, anonymous view, anonymous acceptance, and the order that follows. Every
assertion re-reads persisted rows, so a returned value is never treated as
proof. 23 assertions, including the negative legs that matter:

| Leg | Expected | Assertion |
| --- | --- | --- |
| Draft quote through the portal | nothing | J5 |
| Draft-then-sent quote | visible, total and items correct, no `access_token` / `client_email` / `lead_name` / `contact_id` | J7 |
| Second response to the same token | refused, status unchanged | J9 |
| Another tenant's session | cannot read, cannot transition, cannot create a quote on the lead | J10, J11 |
| Expired quote | cannot be accepted | J12 |
| Bogus / short token | reveals nothing | J13 |
| Public intake of a malformed email or unknown business | refused, nothing persisted | J15 |
| Anonymous direct write to `leads` | still refused | J16 |

### The two assertions that were proven able to fail

A green suite proves nothing until it has been shown to fail for the reason it
exists. Both checks that carry the CRM correction `2d298be` into the revenue
path were negative-controlled on the same database:

| Assertion | Negative control | Result |
| --- | --- | --- |
| J2d — a staff member cannot hand a lead to another person | drop `crm_ownership_authority` on `leads` | **FAILED** with `staff transferred a lead to another person`; restored, passes |
| J2b — a cross-tenant assignee is refused and the row is unchanged | `crm_same_business_refs` still present (correctly independent) | refused `42501`, row unchanged |
| J14 — a visitor's submission is recorded | the chain before `20261222190000` has no intake RPC | not applicable; J14 asserts the new path directly |

One assertion had to be rewritten because it passed for the wrong reason: J2d
originally targeted an `auth.users` id, which the *reference* guard rejects
because it is not a staff row at all — so the authority rule was never
exercised. It now targets a real in-tenant staff id, and only then did the
negative control above become meaningful. This is the same failure mode the
brief warns about: a test that passes because something else failed first.

### Measured this session

| Measurement | Result |
| --- | --- |
| Full migration chain, fresh `postgres:15`, `ON_ERROR_STOP=1` | **473/473 applied, 0 failed** |
| Suites 46 → 48 → 46 on one database | all pass (no cross-suite dependency, re-runnable) |
| `tsc -b --noEmit` | 0 |
| `vitest run` | 1409/1409 (152 files, +14) |
| `npm run build` | clean |
| Contract manifest | regenerated, deterministic (identical on re-run) |
| Design / pricing constitution | hold |
| Governance | RELEASE APPROVED, P0 = 0; `edge.functions` UNKNOWN (no local deno), `security.dependency` FAIL (npm audit, no dependency changed) |
| Browser acceptance (chromium): quote portal + public capture | 3/3 |

### What remains open, stated plainly

1. **Nobody independent has run this.** The brief in
   `CRM_INTEGRITY_INDEPENDENT_VALIDATION_BRIEF.md` is the mechanism; until
   someone else runs it on their own database, `2d298be` and the journey are
   author-verified only.
2. **The browser leg covers chromium locally.** The spec also runs under Mobile
   Safari in CI, which was not available in this environment.
3. **The two new migrations are unapplied to production** (repo policy: commits
   stay local). Until they are applied, the public capture form and the customer
   quote link are fixed in the tree and not in the running product.
4. **The quote portal remains unauthenticated by design** — the token is the
   authorisation. There is no expiry sweep on tokens that were never sent, and
   no rate limit on `get_quote_by_token`. Both are acceptable while tokens are
   48 random characters, and neither is verified here.

## 8. Addendum 2 — five defects the first pass could not see (2026-12-23)

Also **author-side evidence**. Section 7 remains the honest record of what was
believed at the time; this section records what a second pass, driving the same
journey against a fresh 474-migration chain, actually found.

The first pass drove the journey as a *member* and as an *anonymous visitor*.
It did not drive it as **a signed-in visitor who belongs to a different
business**, and it did not try to move a record to a status that is impossible.
Both omissions were load-bearing.

| # | Defect | How it was measured | Status |
| --- | --- | --- | --- |
| D1 | `submit_public_lead` refused every signed-in visitor from another business (`42501`) — an anonymous stranger could enquire, a logged-in stranger could not | the same payload, three identities: anon OK, signed-in other-tenant refused, member OK | fixed |
| D2 | `transition_demand` validated the status *vocabulary* but not the *transition*: `draft → accepted` returned true, recording a customer acceptance that never happened; `accepted → sent` returned true, erasing a real one | called both, then re-read `quotes.status` | fixed |
| D3 | a 3-arg `transition_demand` overload, granted to PUBLIC, validated nothing and wrote no trail | called it, found the status changed with no `demand_activity` row | fixed |
| D4 | `respond_to_quote` persisted the customer's decision but wrote **nothing** to `demand_activity`; the only evidence was a notification the user can delete | counted trail rows for the quote: 0 customer-attributed | fixed |
| D5 | assigning a lead notified nobody | assigned, then counted the assignee's notifications: 0 | fixed |

### The assertion count was not the coverage

Section 7 reports 23 assertions. Six more were needed (J2e, J8d, J14c, J17,
J17d, J17e → **29**), and one existing assertion passed for the wrong reason:
"≥3 activity events" counted the earlier hops, so it was green while the
acceptance itself was absent from the trail. A count of assertions is not a
measure of what they can detect.

### Negative controls, five of five load-bearing

Each control reverts exactly one fix on a database cloned from the fixed one.

| Control | Assertion | Result when reverted |
| --- | --- | --- |
| drop `crm_ownership_authority` | J2d | FAILED — staff transferred a lead |
| restore the pre-fix intake | J14c | FAILED — refused `42501 NOT_AUTHORIZED` |
| restore the pre-fix `transition_demand` | J17 | FAILED — a member marked a draft quote accepted |
| restore the pre-fix `respond_to_quote` | J8d | FAILED — 0 rows in the trail |
| drop the assignment trigger | J2e | FAILED — 0 notifications |

Whole-suite check: `48_…` **fails on the pre-fix chain** and passes on the fixed
one; every other database suite returns identical results on both chains
(13 pre-existing failures, unchanged).

### What this changes in the verdict

Nothing in the release verdict. R1 still blocks certification, and the
production database still does not carry this migration. What changes is the
confidence in the journey's *rules*: the acceptance hop now has an enforced
state machine, a recorded decision, and an assignment that reaches the assignee.

### Still not independently validated

This section is written by the session that made the fixes. It is evidence for
a validator to check, not a validator's verdict.
