# Avenize Reliability Workstream — Rate Limiting and Zero-Downtime Releases

**Date:** 2026-10-27
**Scope:** request-control inventory + token-bucket verdict (Workstream A), release
protocol (Workstream B), load-test plan (Workstream C), tests (Workstream D).
**Release status:** unchanged — **NO-GO**. This workstream does not close the ads gate.

---

## 1. Workspace truth

| Item | Value | How established |
|---|---|---|
| Repository | `github.com/akinsify00511-cpu/fabric.git` | `git remote -v` |
| Branch (audited) | `main` @ `19ab766caaa02ce6f5bd78696a328b428f47030e` | `git rev-parse HEAD` |
| Branch (work) | `fix/reliability-rate-limiting-and-release-protocol` | `git branch --show-current` |
| Working tree | clean before edits; 6 modified + 2 new after | `git status --porcelain` |
| Upstream | 0 ahead / 0 behind `origin/main` | `git rev-list --left-right --count` |
| Clone | shallow/grafted — history-dependent claims were avoided or re-fetched | `git rev-parse --is-shallow-repository` |

**Production deployment path (re-verified, not assumed):**
Cloudflare Workers is authoritative. `docs/operations/CLOUDFLARE_RELEASE.md` states
traffic is served from Cloudflare and that "Vercel Git production deployments are
disabled in `vercel.json`". `wrangler.jsonc` names the Worker `avenize`, entrypoint
`cloudflare/worker.ts`, `workers_dev=false`, static assets from `./dist` bound as
`ASSETS`. The authoritative production workflow is
`.github/workflows/cloudflare-production.yml`.

**Live hosts probed:** `avenize.com` → 200, `app.avenize.com` → 307 (to `/login`
behaviour), `assets.avenize.com` → 200. Supabase project
`kgsgqvatyleetyquffya.supabase.co` reachable.

---

## 2. Rate-limiting matrix

All limiters are **Postgres-backed fixed-window counters**. State lives in
`public.auth_rate_limits` (`identifier`, `action`, `attempts`, `last_attempted_at`,
`locked_until`), which is why a limit holds across Worker instances and Edge isolates
— there is no per-instance state to bypass.

| # | Limiter | Endpoint / trigger | Algorithm | Key | Capacity / window | Storage | Atomicity | Failure behaviour | Caller coverage | Tests | Deployed |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `consume_auth_rate_limit` | passkey challenge + login (`webauthn`) | fixed window + lockout | SHA-256 of `cf-connecting-ip` (hashed, never raw) | 30 / 60s, lockout 300s | `auth_rate_limits` | atomic upsert (`ON CONFLICT DO UPDATE`) | **fail-closed** → 503 | `webauthn` (2 actions) | `21_passkey_rate_limit_rpc`, `45_rate_limiter_semantics` | **LIVE-VERIFIED** |
| 2 | `check_edge_rate_limit` | webhook dispatch (`dispatch-webhooks`) | fixed window | business id | 60 / 60s | `auth_rate_limits` | atomic upsert | **fail-closed** (`throw`) → error | `dispatch-webhooks` | `45_rate_limiter_semantics` | live (RPC present, anon denied 42501) |
| 2a | `check_edge_rate_limit` | business export (`export-business-data`) | fixed window | business id | **10 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `export-business-data` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 2b | `check_edge_rate_limit` | campaign send (`campaign-send`) | fixed window | business id | **20 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `campaign-send` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 2c | `check_edge_rate_limit` | discovery ingest (`discovery-source-ingest`) | fixed window, per-business | business id | **12 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `discovery-source-ingest` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 3 | `enforce_subscription_checkout_rate_limit` | `payment_transactions` INSERT trigger | fixed window | business id + kind | 10 / window (checkout only) | `auth_rate_limits` | trigger, row-level | **fail-closed** | all checkout writers | `45_rate_limiter_semantics` | live |
| 4 | `platform_error_ingest_limits` | `log_platform_error` RPC | fixed window | business id | per reconciliation migration | `platform_error_ingest_limits` | RPC-guarded | fail-closed | error ingest | `20_platform_error_ingest_scope` | live |
| 5 | `maxkb-knowledge` daily cap | KB AI answers | daily quota | business | `DAILY_CAP = 100` | table | RPC | — | `maxkb-knowledge` | edge tests | live |
| 6 | `ask-avenize` daily cap | copilot | daily quota | business | `CAP = 100` | `copilot_daily_usage` | RPC | — | `ask-avenize` | `43_copilot_read_confidentiality` | live |
| 7 | `_shared/security.ts checkRateLimit` | none | in-memory fixed window | caller-supplied | 100 / 60s | **module-scoped Map** | **none (per-isolate)** | n/a | **zero callers** | none | n/a |

**Coverage:** 4 of 37 edge functions enforced a limiter before this session
(`webauthn`, `dispatch-webhooks`, `ask-avenize`, `maxkb-knowledge`). Three expensive,
previously unlimited endpoints are now guarded (rows 2a–2c). Rows 5–7 are quotas or
dead code, not request limits.

**Types are not interchangeable.** This matrix contains request-rate limits (1–3),
a concurrency-adjacent trigger (3), and daily usage quotas (5, 6). A daily quota does
not bound a burst; a fixed window does not bound concurrency. No *concurrency* limit
(semaphore / in-flight cap) exists anywhere in the codebase.

---

## 3. Token-bucket verdict

> **Conclusion 3 — no genuine token bucket was found in the inspected candidate.**

A token bucket requires a bucket capacity, a refill rate over elapsed time,
per-request consumption, atomic state updates, and a deterministic allow/reject with
correct retry timing. Every limiter present has a **fixed window**: `attempts` is
incremented and compared to a threshold; when the window elapses the counter resets
to 1. There is no refill rate, no burst allowance above the steady rate, and no token
arithmetic anywhere in the repository.

Verified by inspection of the canonical definition
(`supabase/migrations/zzzzzzzzzzzzzz_passkey_ip_rate_limit.sql`) and by adversarial
execution (`tests/database/45_rate_limiter_semantics.sql`): after the window elapses
the counter is `1`, not `capacity − elapsed × rate`.

**What a token bucket would and would not change:** for the endpoints above, a fixed
window is sufficient — the requirement is "bound abuse", not "smooth a legitimate
burst". A token bucket would only be justified by a real, measured need to admit
bursts above the steady rate without exceeding a long-run average. No such requirement
was found. **Recommendation: do not add one.** Adding a bucket without that
requirement would be complexity with no measured benefit.

**Deployed vs. source, stated separately:**
- *Source present:* yes for all rows in the matrix.
- *Local tests passing:* yes — `45_rate_limiter_semantics.sql` (3 blocks, negative-tested),
  `edgeRateLimitCoverage.test.ts` (14 assertions, negative-tested).
- *Deployed:* rows 1, 3, 4, 5, 6 live; row 2 live; **rows 2a–2c are committed source
  and are NOT deployed** until the edge functions are redeployed.
- *Live production verification:* **row 1 only**, by bounded live burst (below).

### Live proof (row 1)

34 sequential requests to `webauthn` `generate-authentication-options`, threshold
30/60s:

```
200 ×28 then 429 ×6   →  28 + 2 earlier probes = 30 allowed, exactly at threshold
body: {"error":"Too many passkey attempts. Try again shortly.","retry_after":47}
```

The limiter engages in production at the configured threshold and reports a correct
retry delay. `Retry-After` is returned in the **body**, not as a header — see P2-2.

---

## 4. Release protocol status

**Sequence** (`cloudflare-production.yml`): manual dispatch → typed `PROMOTE` →
main-only enforcement → checkout → typecheck → unit tests → localization gate →
deploy-environment preflight → build + `wrangler deploy` → live verification
(`VERIFY_CLOUDFLARE_LIVE=1`). A failed live verification fails the run.

**Zero-downtime properties that already hold:**

| Property | Status | Evidence |
|---|---|---|
| Atomic artifact swap | **Yes** | Cloudflare Workers deploy is an atomic version switch |
| Immutable content-hashed assets | **Yes** | `worker.ts` sets `max-age=31536000, immutable` on `/assets/*` |
| HTML never cached stale | **Yes** | `/` → `no-cache, no-store, must-revalidate` |
| Old tabs survive a deploy | **Yes** | old chunk hashes remain addressable; SW is `network-first` for navigation |
| Version skew tolerated | **Yes** | `sw.js` `CACHE_VERSION='v11'`, network-first navigation |
| Rollback exists | **Partial** | Cloudflare supports version rollback; the procedure is **not rehearsed** (P1-1) |
| Health check after deploy | **Yes** | `verify-cloudflare-production.mjs` |

**Schema changes are NOT part of the deploy.** `grep` for `migration|supabase db|psql`
in `cloudflare-production.yml` returns nothing. Migrations are applied separately via
`scripts/apply_migrations_live.sh`. This is the correct separation — but it means the
application and the schema can be at different versions with nothing detecting it.

**Remaining downtime risks:**
1. **No expand–migrate–contract discipline enforced.** No gate distinguishes additive
   from destructive migrations. Destructive DDL exists: 1 file with `DROP TABLE`,
   1 with `DROP COLUMN`, 1 with `RENAME`. Any of these combined with a deploy is a
   window where old code meets a new shape.
2. **No tested rollback.** `AVENIZE_DISASTER_RECOVERY.md` documents a Vercel-based
   rollback path ("Vercel redeploy of last-good deployment", "Vercel deployments list
   → promote last-good") that **contradicts the Cloudflare-authoritative reality**. The
   documented RTO of <10 minutes for frontend rollback is therefore unverified and
   points at a disabled platform.
3. **No feature-flag gate.** A faulty feature cannot be disabled without a deploy.
4. **No migration/application version-compatibility check.**

**Version-skew handling that is correct:** payment webhooks are idempotent
(`payment_webhook_events` unique on `(provider, event_id)`), retries exist for
automation runs (`automation_runs` DLQ), and the SPA shell is served explicitly on the
app host.

---

## 5. Implemented changes

All changes are on `fix/reliability-rate-limiting-and-release-protocol`. **Nothing is
pushed or deployed.**

| File | Change | Why necessary |
|---|---|---|
| `supabase/functions/export-business-data/index.ts` | +27 lines: `EXPORTS_PER_HOUR = 10`; `check_edge_rate_limit` after authorization, before any table read | Business-wide export reads every table and streams a large artifact; it was completely unlimited. A retry loop could saturate the database. |
| `supabase/functions/campaign-send/index.ts` | +23 lines: `CAMPAIGNS_PER_HOUR = 20`; limiter after role check, before any provider call | Each send fans out to every active contact through the email provider — real external cost, previously unbounded. |
| `supabase/functions/discovery-source-ingest/index.ts` | +31 lines: `INGEST_RUNS_PER_HOUR = 12`; per-business limiter before any paid search | Up to 50 paid provider searches per run; a client retry loop spends real money. |
| `tests/database/45_rate_limiter_semantics.sql` | **new**, 3 assertion blocks | Encodes threshold, lockout, window reset, server-side clamping, key isolation, and that settlement is never throttled. |
| `tests/frontend/lib/edgeRateLimitCoverage.test.ts` | **new**, 14 assertions | Source guard: a guarded function that loses its limiter fails the build. Also asserts the in-memory helper is never used as a boundary. |
| `.github/workflows/ci.yml` | +11 lines: limiter suite step | Wire the suite into CI. |
| `.github/workflows/avenize-chain-verification.yml` | +5 lines: limiter suite step | Same, for chain verification. |
| `scripts/verify-local-ci.sh` | +1 line: `45_rate_limiter_semantics` | Same, for the zero-cost local route. |

**Design decisions worth recording:**
- **Key is always server-derived.** `export` and `campaign-send` key on
  `business_id` resolved from the caller's own membership; `discovery` checks each of
  the caller's businesses independently so one tenant cannot consume another's
  allowance. No client-supplied value is ever used as the key.
- **Limit after authorization, before expensive work.** An unprivileged caller cannot
  consume the allowance, and a rejected request costs nothing.
- **Fail-closed.** If the limiter is unreachable the request is denied (503), not
  allowed. A limiter outage must not silently become unlimited access.
- **No new dependency.** Reuses the existing Postgres limiter. No Redis, no new
  vendor, no paid middleware.
- **Not added:** edge-level IP limiting for broad abuse (Cloudflare-native, operator
  configuration, P2-1), login/signup limiter (P1-2), concurrency limits (not required
  by any measured need).

---

## 6. Test evidence

**Environment:** Node v24.21.0, npm 11.21.0, Deno 2.9.6, Docker 29.9.2,
psql 17.11, postgres:15 container on port 55432.
**Build under test:** `19ab766` + the working-tree changes above.

### Local CI matrix — the CI-equivalent gate

```
$ scripts/verify-local-ci.sh --with-db
RESULT: PASS — every executed gate passed.
58 gates: 58 PASS / 0 FAIL / 0 BLOCKED
```

Including, specifically:

| Gate | Result |
|---|---|
| typecheck (`tsc -b --force`) | PASS |
| edge functions (deno check + deno test) | PASS |
| unit tests | PASS — **1372/1372** (147 files) |
| production build | PASS |
| migrations apply | PASS — **466/466** on a fresh postgres:15 |
| `db:45_rate_limiter_semantics` | PASS |
| lint (`oxlint`) | PASS — 0 errors (pre-existing warnings only) |

### Limiter semantics suite — with negative controls

`tests/database/45_rate_limiter_semantics.sql`:

```
PASS: limiter semantics — threshold, lockout, reset, clamping and key isolation
PASS: edge limiter — per-key bounding, denial on invalid input
PASS: payment checkout limiter — bounded checkouts, settlement never throttled
```

**Negative controls (the suite was proven able to fail):**

| Injected defect | Result |
|---|---|
| Drop `trg_payment_checkout_rate_limit` | FAIL — `checkout limiter must allow exactly 10 and block 4, got ok=14 blocked=0` |
| Remove the `LEAST`/`GREATEST` clamps from `consume_auth_rate_limit` | FAIL — `lockout must be preserved on repeat call 1, got allowed=f attempts=6` |
| Remove the limiter call from `export-business-data` | `edgeRateLimitCoverage` FAIL — `consume the Postgres limiter` |

Each defect was restored and the suite re-verified PASS.

### Adversarial concurrency (executed on postgres:15)

| Test | Result |
|---|---|
| 60 concurrent `consume_auth_rate_limit` calls, `max=20` | exactly 19 allowed (`max−1`) — no race over-consumption |
| 30 concurrent payment checkouts against a threshold of 10 | held exactly at threshold |
| 25 concurrent `subscription_payment` (settlement) inserts | **all 25 succeeded** — settlement is never throttled |

### Live production verification

| Probe | Result |
|---|---|
| Bounded burst, 34 requests to `webauthn` | 28×200 then 6×429 — engages exactly at the 30 threshold |
| `cf-connecting-ip` present on Supabase Edge | **yes** — no 503; the IP-keyed limiter is functional, not fail-closed |
| `check_edge_rate_limit` live, called by anon with real params | `42501 permission denied` (exists and denies anon — not PGRST202) |
| All 12 stored edge functions live | present; `governance/edge_deployment_plan.json` was **stale** (claimed 10 missing) |
| Live hosts | `avenize.com` 200, `app.avenize.com` 307, `assets.avenize.com` 200 |

### Workstream C — load testing: **NOT RUN**

No load test was executed. `tests/performance/production-smoke.js` was inspected and
the assessment stands: **5 virtual users for 30 seconds against the public homepage** —
a smoke test, not capacity evidence. No staging environment, no synthetic account set,
and no agreed traffic budget are available in this environment, and running staged
load (25/50/100/250/500 VUs) against production is explicitly owner-gated.

**What remains unmeasured:** authenticated CRM/projects/finance capacity, tenant
isolation under concurrency at load, limiter behaviour under real burst, database
connection pressure, and limiter backend saturation. p50/p95/p99 figures are
deliberately absent rather than estimated.

---

## 7. Remaining blockers

### P0 — release blockers (unchanged by this workstream)

| ID | Finding | Impact | Evidence | Owner / next action |
|---|---|---|---|---|
| P0-1 | **CI runner allocation is blocked.** Every job in every workflow reports `runner_id=0`, `steps=0` in ~3s. | No CI evidence can be produced. "All checks red" is not a test signal. | 8 most recent `main` runs all `runner_id=0` (re-verified this session) | Owner: confirm Actions spending limit / quota, or register a self-hosted runner |
| P0-2 | **Real production payment lifecycle not verified end-to-end.** | Ads gate blocker. | `ads-readiness-gate.mjs` → BLOCKED | Owner: run a controlled real transaction |
| P0-3 | **Self-hosted certification workflow wiring incomplete.** | Ads gate FAIL. | `ads-readiness-gate.mjs` → FAIL | Owner / infra |
| P0-4 | **Live production load/capacity unmeasured.** | Cannot claim production readiness under load. | §6 Workstream C | Owner: approve staging load test + budget |

### P1 — high

| ID | Finding | Impact | Evidence | Next action |
|---|---|---|---|---|
| P1-1 | **Rollback procedure is documented against a disabled platform and is not rehearsed.** `AVENIZE_DISASTER_RECOVERY.md` §2/§3 specifies "Vercel redeploy of last-good deployment" and "Vercel deployments list → promote last-good"; Vercel production deploys are disabled. | An incident would follow a path that does not exist; the documented <10 min RTO is unverified. | `AVENIZE_DISASTER_RECOVERY.md` §2–3 vs `CLOUDFLARE_RELEASE.md` + `wrangler.jsonc` | Rewrite for Cloudflare Workers version rollback and rehearse it |
| P1-2 | **No brute-force limiter on login/signup.** `src/lib/authSecurity.ts` exports `checkAuthRateLimit`, `recordAuthFailure`, `resetAuthRateLimit` with **zero callers**; `Login.tsx` and `Signup.tsx` contain no limiting. Protection relies entirely on Supabase GoTrue defaults, which are not visible in this repository. | Password brute-force resistance is inherited, not owned, and cannot be evidenced from the codebase. | grep for each helper across `src/`, `tests/`, `supabase/` returns nothing outside its own file | Decide: wire the helpers or document the GoTrue limits as the control |
| P1-3 | **No expand–migrate–contract gate.** Destructive DDL can be committed alongside a feature with nothing detecting it. | A deploy combined with a destructive migration is a downtime window. | 1 file with `DROP TABLE`, 1 `DROP COLUMN`, 1 `RENAME` | Add a migration-classification check (additive vs destructive) |
| P1-4 | **No feature-flag gate.** A faulty feature cannot be disabled without a deploy. | Slower recovery; higher blast radius. | no flag check in the release workflow | Design flag support with server-side authorization preserved |
| P1-5 | **`discovery-source-ingest` / `campaign-send` / `export-business-data` limiters are not deployed.** | The fixes exist in source only. | §2 rows 2a–2c | Owner approval to redeploy the edge functions |
| P1-6 | **`webauthn` `rpId` is `localhost` in production.** Live probe returned `"rpId":"localhost"`. | Passkeys are bound to the wrong relying-party ID in production — real passkey registration/authentication against `app.avenize.com` would fail origin validation. | live probe response body | Verify `WEBAUTHN_RP_ID` / `WEBAUTHN_ORIGINS` secrets |

### P2 — medium

| ID | Finding | Impact | Evidence | Next action |
|---|---|---|---|---|
| P2-1 | **No edge-level IP limiting for broad abuse.** `cloudflare/worker.ts` contains no rate-limit logic. Only the passkey endpoint is IP-keyed. | Unauthenticated traffic to any non-passkey endpoint has no IP-based bound. | `grep` for rate-limit terms in `worker.ts` → none | Consider Cloudflare-native rate limiting (operator configuration) |
| P2-2 | **`Retry-After` is in the response body, not the header.** | Standard clients and proxies do not back off automatically. | live 429 response: body carries `retry_after`, header absent | Emit the header alongside the body |
| P2-3 | **`rate_limits` table is dead.** Created by migration 038, referenced nowhere in `src/` or `supabase/functions/`. | Dead schema; a misleading second limiter table. | grep → 0 references | Drop or document |
| P2-4 | **`_shared/security.ts checkRateLimit` is an in-memory limiter with zero callers.** | If ever adopted as a boundary it would not hold across isolates. Now guarded against. | grep → only its own definition | Remove it, or document it as UX-only |
| P2-5 | **`security.dependency` governance check FAILs** — production advisory in `dompurify`. | Non-blocking (P2). | `check_production_dependency_vulnerabilities` → `{'production_vulnerabilities': ['dompurify'], 'count': 1}` | Pre-existing; package.json untouched by this session |
| P2-6 | **No limiter observability** (allowed/rejected/failed counts, backend latency). | Cannot see limiter pressure or backend saturation. | no metrics emitted | Add counters in a follow-up |
| P2-7 | **`governance/edge_deployment_plan.json` was stale** (claimed 10 of 11 functions missing; all 12 are live). | Deployment planning is based on wrong data. | live probe of all 12 functions | Regenerate against live |
| P2-8 | **No concurrency limit anywhere.** | A single tenant can open unbounded in-flight expensive requests. | no semaphore / in-flight cap in the codebase | Add only if a measured need appears |

### Verified sound (no action)

- **Limiter atomicity** — `ON CONFLICT DO UPDATE` makes the counter increment atomic;
  concurrency tests confirmed no over-consumption.
- **Server-side clamping** — caller-supplied `max_attempts`, `window_seconds` and
  `lockout_seconds` are bounded; lockout is clamped to a 30s floor and 86400s ceiling.
- **Invalid input denies** — unknown action, empty identifier, non-positive threshold
  all deny rather than allowing.
- **Settlement is never throttled** — provider callbacks are preserved.
- **`cf-connecting-ip` is present on Supabase Edge** — the passkey limiter is not
  silently failing closed in production.
- **RLS lockdown** — `auth_rate_limits` RPCs are revoked from anon/authenticated;
  live probe returns `42501`.

---

## 8. Approval request

The following require explicit owner authorization. **None has been performed.**

1. **Redeploy the three modified edge functions** (`export-business-data`,
   `campaign-send`, `discovery-source-ingest`) to activate the new limiters (P1-5).
2. **Merge / push** the branch `fix/reliability-rate-limiting-and-release-protocol`.
   Nothing is pushed; no PR has been opened.
3. **Run a production load test.** Requires a staging environment, synthetic accounts,
   and an agreed traffic budget. Not attempted (P0-4).
4. **CI runner restoration** — Actions spending limit/quota, or a self-hosted runner
   (P0-1). Outside the repository.
5. **Controlled real payment transaction** to close the payment lifecycle blocker
   (P0-2).
6. **Investigate and correct `WEBAUTHN_RP_ID`** in production (P1-6) — a production
   configuration change.
7. **Cloudflare-native edge rate limiting** for broad abuse (P2-1) — operator
   configuration in the Cloudflare dashboard.
8. **Decide the login/signup brute-force control** (P1-2): wire the existing helpers,
   or document GoTrue limits as the accepted control.

---

## 9. Two outcomes, stated separately

**Outcome 1 — Rate-limiting security.**
A genuine token bucket **does not exist** and is **not required**. What exists is a
Postgres-backed fixed-window limiter that is atomic, tenant-isolated, server-clamped
and fail-closed, and it is **live-verified in production on the passkey endpoint**
(engages at exactly 30/60s with a correct retry delay). The real gap was **coverage**:
4 of 37 edge functions were enforced, and three expensive, previously unlimited
endpoints — business export, campaign send, and paid discovery search — are now
guarded with fail-closed limits, tested locally with negative controls. Those three
are **not yet deployed**. Two genuine weaknesses remain: no owned brute-force control
on login/signup (P1-2), and no edge-level IP limiting for broad abuse (P2-1).

**Outcome 2 — Release resilience.**
Cloudflare Workers gives Avenize an **atomic artifact swap**, immutable content-hashed
assets, a no-store HTML shell, and network-first service-worker navigation, so a
compatible feature deploy does **not** require taking the application offline and old
tabs survive it. What is missing is the *recovery* half and the *schema* half: the
documented rollback procedure targets **Vercel, which is disabled** (P1-1), there is no
tested rollback for the Cloudflare path, no expand–migrate–contract gate (P1-3), and no
feature-flag gate (P1-4). So: interruption-free compatible releases are already
supported by the platform; **safe recovery from a failed release is not yet proven**.

Neither outcome changes the release verdict. **Avenize remains NO-GO** for ads until
the P0 blockers — CI runner allocation, the real payment lifecycle, certification
wiring, and production load evidence — are independently satisfied.
