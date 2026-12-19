# Year-End 2026 Work Register

**Measured:** 2026-12-18 23:05–23:20 UTC against `River-Ways/fabric`, base `main` = `ee85366`.
**Scope:** read-only reconciliation for Issue #974. No branch was merged, closed, overwritten, or deployed.

Every number below was read from the GitHub API, the live production host, or a
local command in this session. Nothing is inferred from older reports. Where a
figure is a heuristic (concept clustering), it is labelled as such.

---

## 1. Headline

| Measure | Value |
|---|---|
| Open pull requests | **306** |
| Drafts | **289** (94%) |
| Not updated since 2026-12-01 | **202** (66%) |
| Created in October / November / December | 88 / 130 / 88 |
| PRs with a duplicate title group | 7 (2 groups) |
| CI runner allocation | **restored** — `runner_id` present, `steps` 5–21 |

The bottleneck is not engineering capacity. It is that **work is created far
faster than it is integrated**. 306 open PRs means no one can state, from the
repository alone, what is finished.

## 2. P0 findings

### P0-1 — Production serves a client that cannot connect to the backend

Evidence, in the order it was gathered:

1. `https://app.avenize.com/` returns 200 and references 10 JavaScript chunks.
2. Every one of those 10 chunks was fetched and scanned. The only Supabase host
   embedded anywhere is `https://placeholder.supabase.co` (`assets/supabase-*.js`).
   No `sb_publishable_*` / `sb_anon_*` key is present in any chunk.
3. `placeholder.supabase.co` does not resolve (`NXDOMAIN`).
4. `src/lib/supabase.ts` constructs the client with exactly those values and has
   no runtime override: `createClient(supabaseUrl || 'https://placeholder.supabase.co', ...)`.
5. The Control Plane run `50269022554` logged the same symptom and stepped around
   it: `Public bundle did not expose a Supabase marker; using authoritative production project URL.`

**Impact:** no sign-in, sign-up, invitation, onboarding, or data read can succeed
on the production app host. Marketing pages are unaffected (they are static).

**Why the guards did not stop it:** `verify-deploy-env` and
`verify-cloudflare-build` both detect this exact artifact, but they run only in
`npm run deploy:cloudflare` (`.github/workflows/cloudflare-production.yml`).
No run of that workflow exists in the last 100 runs. `npm run build` itself
asserted nothing about the Supabase configuration.

**Confirmed publisher (measured, not assumed):** the repository has two
Cloudflare Workers Builds attached — `fabric` and `avenize`. On PRs #968 and
#973 (both opened before this change) `Workers Builds: avenize` **passed**,
i.e. it built and published a bundle carrying the placeholder. On PR #975, whose
only build-affecting change is the new publish gate, `Workers Builds: avenize`
**failed**. Cloudflare's own build is therefore the path that publishes
`app.avenize.com`, and it builds without `VITE_SUPABASE_URL` /
`VITE_SUPABASE_ANON_KEY`. `Workers Builds: fabric` fails on every PR including
the pre-existing ones, which is unrelated to this finding.

**Fixed in this session (repository side):** `scripts/guard-published-bundle.mjs`
now runs at the end of `npm run build` and refuses to finish when a publishing
environment (`WORKERS_CI`, `CF_PAGES`) produces a bundle without a real project
URL and key. It is a no-op for local and PR builds that legitimately run without
credentials. Negative-tested: placeholder + `WORKERS_CI` → exit 1; configured +
`WORKERS_CI` → exit 0; placeholder without a publishing environment → exit 0.

**Still requires the owner:** set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`
in whichever environment publishes `app.avenize.com`, then republish and confirm
the bundle carries a real project URL. The guard converts a silent dead release
into a failed build; it cannot supply the values.

### P0-2 — The contract sentinel has never been able to run the E2E half

`.github/workflows/contract-sentinel.yml` states that "both scripts
self-calibrate the Supabase host + publishable key from the deployed frontend
bundle". That is true of `scripts/verify-production.sh` and false of
`scripts/e2e-production.sh`, which reads `SUPABASE_URL` / `SUPABASE_KEY` from the
environment only. The latest run fails with
`config/supabase FAIL Supabase URL unavailable` before any journey executes.

**Status:** OPEN. Not fixed in this session — the correct fix depends on P0-1
(a bundle that carries the key) or on supplying repository secrets. Fixing the
calibration while production still ships a placeholder would only move the
failure.

### P0-3 — The integration path is absent, not slow

202 of 306 open PRs have not been touched in three weeks. Seven carry duplicate
titles; five of them (`#567`, `#570`, `#571`, `#573`, `#574`) all claim
"enforce active-business isolation". Two (`#867`, `#934`) both fix timer-settings
persistence. Without an integration owner and an order, these cannot be resolved
by adding more PRs.

**Status:** OPEN. Requires an owner decision (section 5).

### P0-4 — Scheduled production verification fails on every run

`Contract Sentinel` (nightly), `Platform Ops Cron` and `Avenize Control Plane`
(all 6-hourly) have failed on every scheduled run since at least 2026-12-15.
The Contract Sentinel cause is P0-2. The Control Plane run returns
`"verdict": "FAIL"` with a mixture of WARN and PASS checklist items; the exact
blocking item has not been isolated yet.

**Status:** OPEN, partially diagnosed. This is the "reliable verification" P0
from Issue #974 and should be the first engineering task after P0-1.

## 3. Concept clusters (heuristic, keyword-based)

| Cluster | Open PRs |
|---|---|
| CI / release / gates | 57 |
| Marketing, lead capture, attribution, SEO | 47 |
| Migrations, contracts, schema, rehearsal | 43 |
| Security, auth, RLS, payments | 25 |
| Brand / identity / visual | 22 |
| Onboarding / signup / invite | 21 |
| CRM / business layer | 10 |
| Docs / audit / register | 6 |
| Email / notifications | 4 |
| Superpowers / agent runtime | 3 |
| Attendance / presence | 3 |
| Unclassified | 65 |

The concentration matters more than the totals: CI and migration work alone is
100 PRs. Those two areas are where repeated, near-identical attempts accumulate,
and they are the areas where an integration owner produces the most leverage.

## 4. Work explicitly named by Issue #974

Measured at query time; all five are draft, all report `mergeable: true` against
`main`, all based on `main`.

| PR | Files | Diff | What it claims | Register verdict |
|---|---|---|---|---|
| #967 | 88 | +11,956 / −1 | Superpowers skills + runtime discovery | Large, unmerged, activation unproven per its own description. Keep; needs an activation test, not a merge. |
| #969 | 68 | +1,268 / −1,077 | Brand identity, motifs, adaptive onboarding | Largest behavioural change of the five. Keep; needs design-constitution + journey evidence. |
| #973 | 2 | +278 / −186 | Marketing lead capture + attribution | Smallest and most contained. Its own description names unresolved insert/RLS, routing, abuse-control and consent-ledger blockers. Keep; treat those as the acceptance criteria. |
| #968 | 1 | +1 / −1 | Protect owner-insights route | One-line guard. Cheapest real win available; verify the route test, then integrate first. |
| #957 | 15 | +2,038 / −55 | Transactional email chain for Customer One | Directly on the Customer One critical path. Keep; depends on deployed edge functions. |

**Proposed integration order** (smallest blast radius first, each independently
verifiable): `#968` → `#958` (deno pin) → `#973` → `#957` → `#963` (column audit)
→ `#969` → `#967`. Nothing is merged by this register.

### P0-2 — Signup is broken at the auth service, independent of the frontend

Found while proving P0-1, using the project's own publishable key against
`https://kgsgqvatyleetyquffya.supabase.co` (verified: the key is anon-scoped —
it is denied by RLS, so it is not a service key).

| Probe | Result |
|---|---|
| `GET /auth/v1/settings` | 200 — signup enabled, email confirmation **required** |
| `POST /auth/v1/signup` | **500** — `Unexpected status code returned from hook: 403` |
| `POST /auth/v1/otp` (create user) | **500** — same hook error |
| `POST /auth/v1/token?grant_type=password` | 400 `invalid_credentials` — login path healthy |
| `POST /auth/v1/recover` | 200 |
| `SELECT count(*) FROM auth.users` | 43 before, 43 after — **no user was created** |

**Corrected finding — the hook is the EMAIL SENDER, not a pre-creation gate.**
The first inference ("no user row, therefore it runs before creation") was wrong.
A recovery request for an **existing** user (`e2e-…@example.com`, one of 30
reserved-domain test accounts) also returns `500 Unexpected status code returned
from hook: 403`. Recovery creates no user, so the hook fires on *sending*, and
GoTrue rolls back the signup transaction when the confirmation email fails —
which is why no row appeared. Recorded because the distinction changes the fix.

What is actually broken, and what is not:

| Path | State | Evidence |
|---|---|---|
| Signup | **broken** | 500 hook 403 |
| Confirmation email | **broken** | same |
| Password recovery | **broken** | 500 hook 403 for an existing user |
| Invitation email | **broken (by inference)** | same send path; not yet exercised |
| Password login for an existing user | **healthy** | endpoint answers correctly; a successful login still needs a real credential to prove it |
| Anonymous data access | **denied** | `401` on `businesses` |

**It is not defined anywhere in the repository.** `grep` for
`before_user_created`, `after_user_created`, `send_email_hook` and `auth_hook`
returns nothing, so it was configured in the Supabase dashboard. Production auth
behaviour is running outside version control, and it is broken.

**Ruled out as the cause:** Cloudflare. Server-style `POST` to
`avenize.com/api/email-hook` → `404`, `app.avenize.com` → `405`, no
`cf-mitigated` header on either. The zone is not challenging the caller.

**Ruled out:** `email-service` returning 403. Its own unauthenticated response is
`401 {"error":"Unauthorized"}`, and its JSON shape differs from what GoTrue
reports. The hook points somewhere else.

**Repair plan (owner action, in order).** Do not disable the hook first —
establish what rule it enforces:
1. Supabase → Authentication → Hooks: identify the enabled send-email hook, its
   URI, and its signing secret.
2. Call that URI directly with the same payload shape and record the status and
   body. A 403 with an HTML body suggests an edge/CDN; a 403 with JSON suggests
   application logic.
3. Decide: repair the endpoint, or repoint the hook at a receiver we control.
   `email-service` is the natural target, but it does **not** implement the
   send-email hook contract today (it accepts `{action:'send'|'process'}` with a
   service-key bearer), so pointing the hook at it would fail.
4. Re-run `node scripts/verify-production-auth.mjs`, then prove delivery with a
   real inbox — a 200 from `/recover` is not proof of delivery.

**Consequence:** fixing the frontend (P0-1) alone would not let a single customer
sign up, and neither would fixing the hook alone.

## 5. Decisions only the owner can make

1. **Restore the publishing path.** The publisher is now known: Cloudflare
   Workers Builds `avenize`. Two viable routes — set `VITE_SUPABASE_URL` and
   `VITE_SUPABASE_ANON_KEY` in that Worker's build environment (smallest
   change), or disable its Git build and publish only through the guarded
   `cloudflare-production.yml`. Until one is done the new gate fails every
   `avenize` build, so production stops receiving deploys. That is deliberate
   fail-closed behaviour: the alternative is continuing to publish an app that
   cannot authenticate. It is also the fastest way to notice the problem.
2. **Backlog policy.** May the 202 stale drafts be closed as
   `superseded`/`abandoned` after a read of each diff, keeping a named subset?
   Nothing in this register closes them.
3. **Integration owner.** One person or agent responsible for the register and
   merge order, with authority to reject duplicate work.
4. **Production apply.** `SUPABASE_DB_URL` is available in this environment. A
   production migration apply is a governed action and is **not** performed
   here. Approve it, or confirm it stays blocked, so the drift item is either
   closed or honestly marked BLOCKED.
5. **January launch shape.** Confirm the controlled 10-business cohort, so
   marketing work targets onboarding quality over volume.

## 6. Mapping to the 13-day programme

| Window | Deliverable | State |
|---|---|---|
| 18–20 Dec | This register; P0 identification; integration order | Register delivered; P0-1 guard shipped |
| 21–23 Dec | P0-1 closed (owner publishes configured bundle); P0-4 root cause isolated; `#968`, `#958` integrated | Not started |
| 24–26 Dec | Customer One journey: `#973`, `#957`, then one end-to-end run with recorded evidence | Not started |
| 27–29 Dec | Independent validation: full gate matrix on merged `main`; staging E2E | Not started |
| 30–31 Dec | Certification decision, honest carry-over list | Not started |

Scorecard rows this register can already answer honestly: "Existing work
reconciled" = **done, with numbers**. Every other row remains open.

## 7. Limits of this register

- Concept clusters are keyword heuristics over titles and branch names, not a
  semantic diff analysis. They locate concentration; they do not prove overlap.
- File-level overlap between PRs was not computed for all 306. It is the next
  measurement, and it is only worth running on the ~30 PRs that survive triage.
- `mergeable: true` is GitHub's current computation, not a test result.
- The production finding is proven from the served artifact, not from a
  signed-in browser session. A signed-in run is impossible precisely because
  the client has no backend to talk to.
