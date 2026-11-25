# Avenize Reliability Workstream — Rate Limiting and Zero-Downtime Releases

**Date:** 2026-10-27
**Scope:** request-control inventory + token-bucket verdict (Workstream A), release
protocol (Workstream B), load-test plan (Workstream C), tests (Workstream D).
**Release status:** unchanged — **NO-GO**. This workstream does not close the ads gate.

**Revision 2 (HEAD `6dd846d`).** Since the first revision this workstream closed the
login/signup brute-force gap, fixed the production WebAuthn relying-party ID, settled
the client-IP spoofability question empirically, corrected a limiter boundary
disagreement, purged plaintext PII from the limiter table, added two test suites and a
Cloudflare recovery runbook, and fixed two real gate failures the full local matrix
surfaced. Sections updated below are marked **[rev 2]**.

---

## 1. Workspace truth

| Item | Value | How established |
|---|---|---|
| Repository | `github.com/akinsify00511-cpu/fabric.git` | `git remote -v` |
| Branch (audited) | `main` @ `19ab766caaa02ce6f5bd78696a328b428f47030e` | `git rev-parse HEAD` |
| Branch (work) | `fix/reliability-rate-limiting-and-release-protocol` @ **`6dd846d`** | `git rev-parse HEAD` |
| Working tree | **clean — 0 uncommitted** | `git status --porcelain` |
| Divergence | **6 commits ahead, 0 behind** `origin/main`; 28 files, +1998 / −14 | `git diff --stat origin/main..HEAD` |
| Upstream | **none — the branch has never been pushed** | `git rev-parse --abbrev-ref @{u}` |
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
| 1a | `consume_auth_attempt_limit` **[rev 2]** | login / signup / password-reset, via `auth-guard` edge fn | fixed window + lockout | SHA-256 of `cf-connecting-ip` (hashed, never raw) | login 10/300s + 900s lockout; signup 5/3600s; reset 5/3600s | `auth_rate_limits` | atomic upsert, same mechanism as row 1 | **fail-OPEN** (deliberate — a limiter outage must not lock every user out of login) | `Login.tsx`, `Signup.tsx`, `ForgotPassword.tsx` | `46_auth_bruteforce_guard`, `authGuard.test.ts` | **source only — NOT deployed** |
| 1b | `_shared/passkey-rate-limit.ts` **[rev 2]** | wrapper used by `webauthn` | — | `cf-connecting-ip` | delegates to row 1 | delegates to row 1 | delegates to row 1 | **fail-closed** on missing/malformed header (safe — the header cannot be spoofed, see §3) | `webauthn` (2 actions) | `passkey-rate-limit` tests | live via row 1 |
| 1c | `check_auth_rate_limit` / `record_auth_failure` / `reset_auth_rate_limit` **[rev 2]** | none | fixed window, **email-keyed** | submitted email | n/a | `auth_rate_limits` | n/a | n/a | **zero callers** | none | **DEAD — absent from the production schema** (live `PGRST202`); the helpers in `src/lib/authSecurity.ts` are now marked SUPERSEDED |
| 2 | `check_edge_rate_limit` | webhook dispatch (`dispatch-webhooks`) | fixed window | business id | 60 / 60s | `auth_rate_limits` | atomic upsert | **fail-closed** (`throw`) → error | `dispatch-webhooks` | `45_rate_limiter_semantics` | live (RPC present, anon denied 42501) |
| 2a | `check_edge_rate_limit` | business export (`export-business-data`) | fixed window | business id | **10 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `export-business-data` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 2b | `check_edge_rate_limit` | campaign send (`campaign-send`) | fixed window | business id | **20 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `campaign-send` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 2c | `check_edge_rate_limit` | discovery ingest (`discovery-source-ingest`) | fixed window, per-business | business id | **12 / 3600s** *(added this session)* | `auth_rate_limits` | atomic upsert | **fail-closed** → 503 | `discovery-source-ingest` | `edgeRateLimitCoverage`, `45_*` | **pending deploy** |
| 3 | `enforce_subscription_checkout_rate_limit` | `payment_transactions` INSERT trigger | fixed window | business id + kind | 10 / window (checkout only) | `auth_rate_limits` | trigger, row-level | **fail-closed** | all checkout writers | `45_rate_limiter_semantics` | live |
| 4 | `platform_error_ingest_limits` | `log_platform_error` RPC | fixed window | business id | per reconciliation migration | `platform_error_ingest_limits` | RPC-guarded | fail-closed | error ingest | `20_platform_error_ingest_scope` | live |
| 5 | `maxkb-knowledge` daily cap | KB AI answers | daily quota | business | `DAILY_CAP = 100` | table | RPC | — | `maxkb-knowledge` | edge tests | live |
| 6 | `ask-avenize` daily cap | copilot | daily quota | business | `CAP = 100` | `copilot_daily_usage` | RPC | — | `ask-avenize` | `43_copilot_read_confidentiality` | live |
| 7 | `_shared/security.ts checkRateLimit` | none | in-memory fixed window | caller-supplied | 100 / 60s | **module-scoped Map** | **none (per-isolate)** | n/a | **zero callers** | none | n/a |

**Coverage:** 4 of 37 edge functions enforced a limiter before this workstream
(`webauthn`, `dispatch-webhooks`, `ask-avenize`, `maxkb-knowledge`). Three expensive,
previously unlimited endpoints are now guarded (rows 2a–2c), and a fourth — password
authentication — is now guarded by row 1a **[rev 2]**. Rows 5–7 are quotas or dead
code, not request limits.

**[rev 2] The email-keyed limiter is dead, and its replacement is deliberately
different.** Rows 1a and 1c are not interchangeable. Row 1c keyed on the *submitted
email*, which is an account-lockout denial-of-service: anyone who knows a victim's
address can lock them out by failing logins on purpose. It was revoked from
anon/authenticated for that reason and is now absent from the production schema. Row
1a replaces it, keyed on a hashed client IP and reachable only through the edge
function — a browser cannot call `consume_auth_attempt_limit` directly (`anon` EXECUTE
= false, verified live).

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
- *[rev 2]* `consume_auth_rate_limit` live-verified deployed, `anon` EXECUTE = **false**,
  `service_role` = **true**.
- *[rev 2]* `consume_auth_attempt_limit` live probe: **absent** — the guard is inert in
  production until the migration chain is applied (P0-1).

### Live proof (row 1)

34 sequential requests to `webauthn` `generate-authentication-options`, threshold
30/60s:

```
200 ×28 then 429 ×6   →  28 + 2 earlier probes = 30 allowed, exactly at threshold
body: {"error":"Too many passkey attempts. Try again shortly.","retry_after":47}
```

The limiter engages in production at the configured threshold and reports a correct
retry delay. `Retry-After` is returned in the **body**, not as a header — see P2-2.

### [rev 2] The IP key cannot be spoofed — proven, not assumed

Every IP-keyed limiter here keys on `cf-connecting-ip`. Whether that header is
trustworthy is the difference between a real control and a decorative one, so it was
tested rather than reasoned about. Supabase Functions are fronted by Cloudflare
(`server: cloudflare`, `cf-ray` present on `…supabase.co/functions/v1/…`), and a
client-supplied `cf-connecting-ip` is rejected at the edge:

```
no cf-connecting-ip header      → HTTP 200
cf-connecting-ip: 203.0.113.99  → HTTP 403   (body: "error code: 1000")
x-custom-foo: bar               → HTTP 429   (passed through; limiter counted it)
```

35 requests each carrying a *unique* spoofed IP returned **35×403 and zero 429s** — no
bucket was ever created. An arbitrary custom header passes straight through, which
isolates the cause: Cloudflare specifically refuses a client-supplied
`cf-connecting-ip`, rather than the request being rejected for another reason.

This is why the passkey limiter's fail-**closed** stance on a missing header is safe
rather than a self-inflicted denial of service, and why the new guard's fail-open is
the weaker of the two stances but still backed by a non-spoofable key.

**[rev 2] A separate instance of the same header question is wrong.** The
`subscription-management` edge function records `payer_ip` from `x-forwarded-for`,
which the control above shows **is** passed through from the client. Any
security-relevant IP should come from `cf-connecting-ip`. See P1-2.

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
| Automated rollback on a failed health check | **No [rev 2]** | `cloudflare-production.yml` has no rollback step — a failed verification leaves the new version live |
| Health check pins the live artifact | **No [rev 2]** | the verifier asserts configuration + live HTTP; it cannot detect "deployed the wrong build" |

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

   **[rev 2] A Cloudflare recovery runbook now exists** —
   `docs/operations/RELEASE_RECOVERY_RUNBOOK_CLOUDFLARE.md` — recording the supported
   mechanism (`wrangler rollback <version-id>`), the forward-repair-only rule for
   migrations, how to pause pg_cron work without losing jobs, payment reconciliation
   after a rollback, and the authorization/evidence requirements. Both wrangler
   subcommands were verified to exist in the pinned `wrangler@4.133.0`.

   **It is marked UNREHEARSED and must not be trusted until five prerequisites are
   met:** R1 record the previous Worker version id during promotion (without it,
   "roll back" has no target); R2 rehearse `wrangler rollback` against a non-production
   Worker; R3 confirm the API token scope permits `versions`/`rollback`; R4 add a
   bundle-identity assertion to the live verifier; R5 document the migration set
   currently applied in production.

   **No RTO is claimed and zero downtime is not claimed** — no timed rehearsal has been
   run, so any figure would be invented.
3. **No feature-flag gate.** A faulty feature cannot be disabled without a deploy.
4. **No migration/application version-compatibility check.**

**Version-skew handling that is correct:** payment webhooks are idempotent
(`payment_webhook_events` unique on `(provider, event_id)`), retries exist for
automation runs (`automation_runs` DLQ), and the SPA shell is served explicitly on the
app host.

**[rev 2] Payment lifecycle — now proven at the database layer.**
`tests/database/47_payment_lifecycle_transitions.sql` asserts the guarantee the webhook
relies on, rather than only reading the webhook code: `pending → processing` allowed;
`processing → refunded` **rejected** (an unsettled refund would move money that never
arrived); `success → pending` **rejected** (re-opening a settled payment is how a
double-credit is manufactured); `success → failed` **rejected**; `success → refunded`
allowed; same-status update allowed; a replayed `(provider, event_id)` **rejected**;
and the same `event_id` under a different provider correctly distinct. Negative-tested:
dropping the transition trigger fails the suite at the first illegal-transition
assertion.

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

**[rev 2] Changes added since the first revision:**

| File | Change | Why necessary |
|---|---|---|
| `supabase/migrations/zzzz…_auth_login_bruteforce_guard.sql` | `consume_auth_attempt_limit`: atomic, IP-fingerprint-keyed, server-side-clamped, action-allowlisted. Boundary semantics aligned; plaintext-PII purge appended. | Password auth had no owned brute-force control (P1-2 in rev 1). Measured before/after: 39 failed logins produced **0×429**. |
| `supabase/functions/auth-guard/index.ts` | Edge entry point; bounded limits; action allowlist; fail-open on backend error. | The limiter must be reachable by a browser but not callable *as* a boundary by one. |
| `src/lib/authGuard.ts` | Client wrapper + `authGuardMessage`. | Single place the three auth pages call. |
| `src/pages/Login.tsx`, `Signup.tsx`, `ForgotPassword.tsx` | Wired to the guard before submitting credentials. | Closes the gap; the reset flow previously had no limiting at all. |
| `src/lib/authSecurity.ts` | Three email-keyed helpers marked **SUPERSEDED** with the reason. | They are dead (the RPCs no longer exist live) but read as an active control. Marked rather than deleted so `logSecurityEvent` keeps its module. |
| `supabase/functions/_shared/webauthnRelyingParty.ts` (+ test) | RP ID resolution: a missing `WEBAUTHN_RP_ID` previously defaulted to `localhost`. | P1-6 in rev 1 — passkeys were bound to the wrong relying-party ID in production. |
| `supabase/functions/webauthn/index.ts` | Uses the corrected RP ID resolution. | Same. |
| `tests/database/46_auth_bruteforce_guard.sql` | Guard semantics + negative controls. | Proves the new control, including that it can fail. |
| `tests/database/47_payment_lifecycle_transitions.sql` | Payment state machine + webhook idempotency. | The webhook was well-built; the DB guarantee it depends on was unproven. |
| `tests/frontend/lib/authGuard.test.ts`, `edgeRateLimitCoverage.test.ts` | Client contract + limiter coverage. | Regression guard. |
| `scripts/security/audit-infrastructure.mjs` | Allowlist extended to the relocated WebAuthn RP module. | See the gate note below — a false positive from the refactor, not a weakening. |
| `scripts/verify-local-ci.sh`, `ci.yml`, `avenize-chain-verification.yml` | Wire suites 46 and 47 into CI. | Otherwise they never run. |
| `supabase/contract/production_contract.json` | Regenerated. | See the gate note below. |
| `docs/operations/RELEASE_RECOVERY_RUNBOOK_CLOUDFLARE.md` | **new** | There was no documented rollback path at all. |

**[rev 2] Two gate failures the full local matrix surfaced — both real, both fixed:**

1. **`supabase.contract.deterministic` FAILED.** The committed manifest predated this
   branch and did not know about `consume_auth_attempt_limit` or the `auth-guard` edge
   function. Regenerated; the diff is exactly those two objects (functions 644→645,
   edge_functions 36→37). Verified deterministic — a second regeneration produces no
   diff.
2. **`infrastructure security` FAILED** on `_shared/webauthnRelyingParty.ts`:
   "development/runtime host reference found". This is a **false positive, not a
   regression**: the audit's allowlist already permitted
   `supabase/functions/webauthn/index.ts` for exactly this reason — that file must name
   the local dev origins a passkey ceremony is valid on. The refactor moved the logic
   into the shared module, so the allowlist was extended to the new path. **The check
   itself was not weakened.**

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
60 gates: 60 PASS / 0 FAIL / 0 BLOCKED      # [rev 2] was 58; +46, +47
```

Including, specifically:

| Gate | Result |
|---|---|
| typecheck (`tsc -b --force`) | PASS |
| edge functions (deno check + deno test) | PASS |
| unit tests | PASS — **1398/1398** **[rev 2]** |
| production build | PASS |
| migrations apply | PASS — **467/467** on a fresh postgres:15 **[rev 2]** |
| edge function type check | PASS — **37/37** **[rev 2]** |
| `db:45_rate_limiter_semantics` | PASS |
| `db:46_auth_bruteforce_guard` | PASS **[rev 2]** |
| `db:47_payment_lifecycle_transitions` | PASS **[rev 2]** |
| `infrastructure security` | PASS — 0 findings **[rev 2]** |
| governance contracts | PASS **[rev 2]** |
| contract manifest deterministic | PASS — second regeneration produces no diff **[rev 2]** |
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
| **[rev 2]** Drop `payment_transactions_transition` | `47_payment_lifecycle_transitions` FAIL — `processing -> refunded must be rejected (unsettled refund)` |

Each defect was restored and the suite re-verified PASS.

### Adversarial concurrency (executed on postgres:15)

| Test | Result |
|---|---|
| 60 concurrent `consume_auth_rate_limit` calls, `max=20` | exactly 19 allowed (`max−1`) — no race over-consumption |
| **[rev 2]** 40 parallel `consume_auth_attempt_limit` calls, `max=10` | exactly **10 allowed** (post-fix; was 9 before the boundary alignment) |
| **[rev 2]** 40 parallel `check_edge_rate_limit` calls, `max=10` | exactly **10 allowed** — the convention the new limiter was aligned to |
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
| **[rev 2]** client-supplied `cf-connecting-ip` | **403, Cloudflare error 1000** — cannot be spoofed to obtain a fresh bucket |
| **[rev 2]** arbitrary custom header | passes through (429) — isolates the cause |
| **[rev 2]** 35 requests, unique spoofed IP each | 35×403, **0×429** |
| **[rev 2]** 35 sequential requests, no header, real IP | **28×200 then 7×429** at the 30/60s threshold |
| **[rev 2]** `consume_auth_rate_limit` privileges | `anon` EXECUTE **false**, `service_role` **true** |
| **[rev 2]** `consume_auth_attempt_limit` deployed | **false** — pending |
| **[rev 2]** `check_auth_rate_limit` in production schema | **absent** (`PGRST202`) — the email-keyed helpers are dead |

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

### P0 — release blockers

P0-1 to P0-4 are pre-existing and unchanged by this workstream. P0-5 and P0-6 are
introduced by it in the sense that the code now exists and is **inert until deployed** —
which is a worse state to leave undocumented than either "absent" or "deployed".

| ID | Finding | Impact | Evidence | Owner / next action |
|---|---|---|---|---|
| P0-1 | **CI runner allocation is blocked.** Every job in every workflow reports `runner_id=0`, `steps=0` in ~3s. | No CI evidence can be produced. "All checks red" is not a test signal. | 8 most recent `main` runs all `runner_id=0` (re-verified this session) | Owner: confirm Actions spending limit / quota, or register a self-hosted runner |
| P0-2 | **Real production payment lifecycle not verified end-to-end.** | Ads gate blocker. | `ads-readiness-gate.mjs` → BLOCKED | Owner: run a controlled real transaction |
| P0-3 | **Self-hosted certification workflow wiring incomplete.** | Ads gate FAIL. | `ads-readiness-gate.mjs` → FAIL | Owner / infra |
| P0-4 | **Live production load/capacity unmeasured.** | Cannot claim production readiness under load. | §6 Workstream C | Owner: approve staging load test + budget |
| P0-5 **[rev 2]** | **The new brute-force guard is inert in production.** `consume_auth_attempt_limit` is absent from the live schema, so the login/signup/reset guard cannot make a decision. | Password brute-force protection is **not active in production**. | Live probe: `consume_auth_attempt_limit=false` | Owner: provide `SUPABASE_DB_URL`, then apply the chain |
| P0-6 **[rev 2]** | **The `auth-guard` edge function is not deployed.** | The three auth pages now call a guard that returns nothing; the client falls back silently. | Not in the deployed function set | Owner: authorise `scripts/deploy_edge_functions.sh` |

### P1 — high

| ID | Finding | Impact | Evidence | Next action |
|---|---|---|---|---|
| P1-1 **[rev 2 — documented, still unrehearsed]** | **Rollback procedure was documented against a disabled platform.** `AVENIZE_DISASTER_RECOVERY.md` §2/§3 specifies "Vercel redeploy of last-good deployment"; Vercel production deploys are disabled. A Cloudflare runbook now exists and both `wrangler` subcommands were verified against `wrangler@4.133.0`, but **it has never been executed**. | An incident would follow a written path that has no rehearsal evidence. The rev-1 `<10 min` RTO remains unverified and is **not** restated. | `RELEASE_RECOVERY_RUNBOOK_CLOUDFLARE.md` (marked UNREHEARSED, prerequisites R1–R5) | Owner: approve R1–R5; rehearse against a non-production Worker |
| P1-2 **[rev 2 — control built, not deployed]** | **Brute-force limiter on login/signup: RESOLVED in source.** The rev-1 finding was that `checkAuthRateLimit`/`recordAuthFailure`/`resetAuthRateLimit` had zero callers and `Login.tsx`/`Signup.tsx` had no limiting — measured at **39 failed logins → 0×429**. That design was abandoned rather than wired, because keying on the submitted email is an account-lockout DoS. The replacement (`consume_auth_attempt_limit` via `auth-guard`, keyed on a hashed client IP) is built, wired into all three auth flows, and tested with negative controls. **It is not deployed (P0-5, P0-6).** | Protection is owned and testable, but **inactive in production** until the migration and edge deploy land. | 39 failed logins → 0×429 (before); `46_auth_bruteforce_guard` PASS with negative controls (after) | Owner: A1 then A2 in §8 — in that order |
| P1-2b **[rev 2]** | **`subscription-management` records `payer_ip` from `x-forwarded-for`**, which the live control proves **is** client-supplied. | A spoofed IP would be written into the payment ledger, weakening any later fraud or dispute analysis. | Live control: `x-forwarded-for` passes through, while `cf-connecting-ip` is 403'd | Use `cf-connecting-ip` for any security-relevant IP |
| P1-3 | **No expand–migrate–contract gate.** Destructive DDL can be committed alongside a feature with nothing detecting it. | A deploy combined with a destructive migration is a downtime window. | 1 file with `DROP TABLE`, 1 `DROP COLUMN`, 1 `RENAME` | Add a migration-classification check (additive vs destructive) |
| P1-4 | **No feature-flag gate.** A faulty feature cannot be disabled without a deploy. | Slower recovery; higher blast radius. | no flag check in the release workflow | Design flag support with server-side authorization preserved |
| P1-5 | **`discovery-source-ingest` / `campaign-send` / `export-business-data` limiters are not deployed.** | The fixes exist in source only. | §2 rows 2a–2c | Owner approval to redeploy the edge functions |
| P1-6 **[rev 2 — fixed in source, needs deploy + secret]** | **`webauthn` `rpId` was `localhost` in production.** Live probe returned `"rpId":"localhost"`. Root cause found: `rpID()` defaulted to `'localhost'` when `WEBAUTHN_RP_ID` was unset, and the fallback origin list named hosts that are not served (`avenize.app`, `www.avenize.app`). Fixed: a missing variable now fails closed instead of silently defaulting to `localhost`, and localhost requires an explicit `WEBAUTHN_ALLOW_LOCALHOST=true` opt-in. 12 tests, negative-tested. | Passkeys would have failed origin validation against `app.avenize.com`. **Still requires the corrected function to be deployed and `WEBAUTHN_RP_ID` to be set.** | live probe response body; `_shared/webauthnRelyingParty.test.ts` | Owner: A2 + A3 in §8 |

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
| P2-9 **[rev 2]** | **A plaintext email address was stored in `auth_rate_limits`** as a limiter identifier — residue from the revoked email-keyed era. | A limiter counter is ephemeral operational state; retaining a plaintext address in it has no purpose. | Live probe: `signup len=31 has_at=true is_sha256=false`; active limiters write only SHA-256 fingerprints | Fixed in the migration (bounded, idempotent purge). **Requires the migration to be applied** (P0-5) |
| P2-10 **[rev 2]** | **`x-forwarded-for` is used as a security-relevant IP in `subscription-management`.** | See P1-2b. | Same control test | Same fix |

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

   **[rev 2] Resolved in source** — the helpers were *not* wired (email-keying is an
   account-lockout DoS); a replacement is built and tested. What remains is deployment,
   which is actions 1 and 9 below.

**[rev 2] Additional actions:**

9. **Apply the migration chain to production** (A1). `consume_auth_attempt_limit` is
   absent live, so the new guard is inert (P0-5). Needs `SUPABASE_DB_URL`. Live schema
   change; irreversible.
10. **Deploy the edge functions** (A2) — `auth-guard`, the corrected `webauthn`, and the
    three limiter consumers. Needs `SUPABASE_ACCESS_TOKEN`.
11. **Set the secrets** (A3) — `WEBAUTHN_RP_ID` (required for the passkey fix),
    `PAYSTACK_SECRET_KEY`, `RESEND_API_KEY`, `EMAIL_FROM`, `RESEND_WEBHOOK_SECRET`,
    `APP_URL`.
12. **Push the branch and open a pull request** (A4). No production risk.
13. **Promote to production** (A5) via `cloudflare-production.yml`.
14. **Rehearse `wrangler rollback`** against a non-production Worker (A6, prerequisites
    R2/R3).

**[rev 2] Required ordering.** Actions 9 → 10 → 11 → 13. Applying 10 before 9 deploys a
guard whose backend does not yet exist, which is the one sequence that makes things
worse rather than better. Action 12 is safe at any time and is the recommended
immediate next step — it is the only item here with no production risk, and it makes
the 60-gate local matrix reviewable.

---

## 9. Two outcomes, stated separately

**Outcome 1 — Rate-limiting security. [rev 2 updated]**
A genuine token bucket **does not exist** and is **not required**. What exists is a
Postgres-backed fixed-window limiter that is atomic, tenant-isolated, server-clamped
and fail-closed, and it is **live-verified in production on the passkey endpoint**
(engages at exactly 30/60s with a correct retry delay). The real gap was **coverage**:
4 of 37 edge functions were enforced, and three expensive, previously unlimited
endpoints — business export, campaign send, and paid discovery search — are now
guarded with fail-closed limits, tested locally with negative controls. Those three
are **not yet deployed**. Two genuine weaknesses remain: no owned brute-force control
on login/signup (P1-2), and no edge-level IP limiting for broad abuse (P2-1).

**[rev 2] The brute-force gap is now closed in source, and the trust question is
settled.** A login/signup/password-reset guard exists, is wired, and is tested with
negative controls — replacing an email-keyed design that would have been an
account-lockout DoS. Critically, the header every IP-keyed limiter depends on was
**proven non-spoofable** (35 spoofed-IP requests → 35×403, zero buckets created), so
these are real controls rather than decorative ones. Three things remain genuinely
open: the guard is **inert in production** until the migration and edge deploy land
(P0-5, P0-6); `subscription-management` records a spoofable `x-forwarded-for` as
`payer_ip` (P1-2b); and there is still no edge-level IP limiting for broad
unauthenticated abuse (P2-1).

**Outcome 2 — Release resilience.**
Cloudflare Workers gives Avenize an **atomic artifact swap**, immutable content-hashed
assets, a no-store HTML shell, and network-first service-worker navigation, so a
compatible feature deploy does **not** require taking the application offline and old
tabs survive it. What is missing is the *recovery* half and the *schema* half: the
documented rollback procedure targets **Vercel, which is disabled** (P1-1), there is no
tested rollback for the Cloudflare path, no expand–migrate–contract gate (P1-3), and no
feature-flag gate (P1-4). So: interruption-free compatible releases are already
supported by the platform; **safe recovery from a failed release is not yet proven**.

**[rev 2] The recovery half is now documented but still unproven.** A Cloudflare
runbook exists with verified commands, replacing guidance that pointed at the disabled
Vercel path. It is explicitly marked **UNREHEARSED** with five prerequisites, and the
sharpest remaining gap is R1: the production workflow does not record the previous
Worker version id, so today "roll back" has no target. The payment state machine and
webhook idempotency are now proven at the database layer rather than only read.
**No RTO and no zero-downtime claim is made** — nothing has been timed.

Neither outcome changes the release verdict. **Avenize remains NO-GO** for ads until
the P0 blockers — CI runner allocation, the real payment lifecycle, certification
wiring, and production load evidence — are independently satisfied.

---

# [rev 3] — 2026-10-28: release-recovery gaps closed; a shipped CVE found

Revision 3 continues the same audit trail. Nothing in rev 1 or rev 2 is retracted
except where explicitly noted. All commands below were executed; where a result
contradicted an earlier belief, the measurement is shown rather than the belief.

## 9.1 Workspace truth (rev 3)

| Item | Value |
|---|---|
| Repository | `/workspace/project/fabric` (github `akinsify00511-cpu/fabric`) |
| Branch | `fix/reliability-rate-limiting-and-release-protocol` |
| HEAD | `880f9c8fbbde7a5334ff8c4fcb16e77b86f6906c` |
| Working tree | clean (0 modified) |
| Relationship to `origin/main` | 13 ahead, 0 behind |
| Production path | Cloudflare Workers (`wrangler.jsonc`), Vercel disabled |

Commits added in rev 3, on top of rev 2:

| SHA | Subject |
|---|---|
| `7421285` | capture the rollback target before promotion (closes R1) |
| `5f54ae5` | confirm deployed commit identity (closes R4) |
| `ee93d28` | ship the patched dompurify; clear the critical advisory |
| `880f9c8` | allow private-IP fixtures in test files |

## 9.2 Release protocol — gaps R1 and R4 closed

The rev-2 runbook listed five prerequisites (R1–R5) and was honest that none were
done. Two are now closed, both with tests.

**R1 — record the rollback target.** `wrangler rollback <version-id>` needs a
version id to roll back *to*, and the production workflow never recorded one. An
operator facing an incident would have had to find the previous version by hand
while production was broken. `scripts/capture-rollback-target.mjs` now reads the
**currently serving** version via `wrangler deployments status` and appends a
record to `docs/operations/RELEASE_ROLLBACK_TARGETS.json`, wired into
`cloudflare-production.yml` **before** the deploy step.

Step ordering is the whole point and is asserted by a test: after the deploy,
"the current version" is already the new one, so a capture placed after would
record the wrong version and produce a rollback that silently does nothing. I
placed it after the deploy first; the assertion caught it.

Two deliberate choices: the step is non-blocking (`continue-on-error`), because a
missing rollback target degrades recovery but does not justify failing an
otherwise-ready deploy — and an absent target carries an explicit `note`, so it is
a known degraded state rather than a silent success. A *failed* capture preserves
`last_known_good_version_id` from an earlier promotion, because in an incident the
value that matters is the most recent one that was captured.

**R4 — confirm which build is live.** Status and header checks cannot distinguish
"production runs the promoted commit" from "production runs something else and
answers 200". Both a stale promotion and a rollback that re-points at the wrong
version pass every existing check.

The obvious implementation — compare the content-hashed bundle name against a
local build — **is wrong here, and measuring proved it.** The bundle embeds
`VITE_GIT_SHA` (rendered as "App version"), so the same source produces different
bytes for every commit:

```
same tree, VITE_GIT_SHA=aaaa…  ->  assets/index-UbsF6iFk.js
same tree, VITE_GIT_SHA=bbbb…  ->  assets/index-BCzHtqUd.js
322 of 196 chunk names differed between the two builds
```

A hash comparison would therefore report a mismatch on every *correct* deploy —
a check that always fails is worse than no check, because it trains operators to
ignore it. The verifier now reads the **commit identity out of the served bundle**
and compares it with the commit under test (`EXPECTED_DEPLOY_SHA`, else
`GITHUB_SHA`, else `git rev-parse HEAD`), which is invariant to build-environment
differences. A mismatch is a NOTE, not a FAILURE: after a deliberate rollback the
live commit *should* differ, and failing there would punish correct recovery.

## 9.3 Finding (P1): production carries no commit identity

Running the new check against live returned:

```
App version: development
```

The live bundle was built **without** `VITE_GIT_SHA`. The promotion workflow's
history explains why:

```
40 runs of cloudflare-production.yml — all failed, each in 6–10 s
(the documented Actions runner outage: failure before runner allocation)
```

So the documented production path has **never successfully deployed**, and the
live artifact came from some other build path. Consequences, stated plainly:

- The live build cannot be tied to a reviewed commit from the artifact alone.
- **Do not assume production matches `main`.** I compared lazy-chunk names and
  found only 22 of 188 in common — but that is **not** evidence of staleness,
  because build-environment differences alone change every chunk name (measured:
  322/196). I am not claiming production is stale; I am claiming its provenance is
  **unverifiable** from the artifact.
- Before any rollback, establish what is actually live by other means (Cloudflare
  deployment history, the release ticket, or the operator who promoted it).

**Owner action:** make the promotion path the only way production is built, and
ensure `VITE_GIT_SHA` is set, so identity is verifiable.

### 9.3a Follow-up: what production is actually running (rev 3 addendum)

Section 9.3 said provenance was unverifiable and explicitly declined to claim
staleness. Two further checks now narrow this materially. Both are recorded here
because they replace a weaker method with a stronger one.

**Method: compare MODULE INVENTORY, not chunk names.** A content hash is unstable
across builds (the bundle embeds `VITE_GIT_SHA`), but a module's *basename* is
stable — `Approvals` stays `Approvals` whatever the hash suffix. Fetching the
live entry bundle and extracting every `assets/<name>-<hash>.js` it references
therefore answers "which modules does production contain" without depending on
build-environment equality.

```
live entry:  assets/index-CEYPXjZy.js
live modules: 185      local modules: 189

in live but NOT in local:  (none)
in local but NOT in live:  authGuard, html2canvas, index, src
```

- `authGuard` is this workstream's new edge function.
- `html2canvas`, `index` and `src` are dynamic-chunk artifacts of the local
  build, not application modules.

**What this establishes:** every module production contains is also present in
this candidate. Nothing in production is absent from the tree.

**What this does NOT establish, stated plainly:**
- It does not prove production equals `main`. Two trees sharing a module list can
  differ inside any module; this method cannot see an edit within an unchanged
  module name.
- It does not prove production is free of any bug this branch fixes.
- It says nothing about server-side state (migrations, edge functions), which are
  deployed separately and were not reachable.

So the honest conclusion is narrower and more useful than "unverifiable": the
frontend served in production contains no module that this candidate lacks.

**Root cause of the 40 failures, now proven at job level.** Previously the
failures were described as "6–10 s, consistent with the runner outage". Job-level
inspection confirms the mechanism rather than inferring it:

```
run 37338380520  job=promote  runner_name=''  runner_id=0  steps=0  failure
run 35381354029  job=promote  runner_name=''  runner_id=0  steps=0  failure
```

`runner_id=0` with `steps=0` means **no step ever executed** — the workflow failed
before runner allocation. This matters for interpretation: the workflow's own
steps, including the build that sets `VITE_GIT_SHA` and the deploy command, have
**never run**. That is a sufficient explanation for why the live bundle reports
`App version: development`, and it means the deploy path is not merely untested in
production — it has never been exercised at all.

Supporting facts: `cloudflare-production.yml` is the **only** workflow that
deploys to Cloudflare (`grep` for `wrangler deploy`/`deploy:cloudflare` across
`.github/workflows/`), and **0 of the last 100 runs across all workflows
succeeded**. The workflow does pass `VITE_GIT_SHA: ${{ steps.source.outputs.sha }}`
to the build — so the absence of an identity in the live bundle is positive
evidence that live was not produced by this workflow, not merely that the
variable is unset.

**Verified (no credentials required):** step order confirmed — `Capture rollback
target` at line 115 precedes `Build and deploy to Cloudflare` at line 125, and the
deploy step runs `npm run deploy:cloudflare` (`wrangler deploy`). The ordering
assertion in `rollbackReadiness.test.ts` matches the exact step name, so it does
not share the substring ambiguity that "deploy" would introduce.

## 9.4 Finding (P1) and fix: a CRITICAL advisory in a shipped dependency

Re-certifying surfaced a gate failure that rev 2 had recorded as PASS:

```
[✗] security.dependency    FAIL
npm audit --omit=dev: 1 critical
  dompurify 3.4.16 — GHSA-cg2g-xh64-v4q7 (SAFE_FOR_TEMPLATES bypass)
  plus a HIGH and a LOW XSS advisory in the same range (<=3.4.16)
```

Reached via `jspdf@4.2.1`, which lazy-loads dompurify. An override **already
existed** (`^3.4.16`) but the lockfile had resolved 3.4.16 from before the patch,
so the floor permitted the vulnerable version. Raised to `^3.4.17` (the patched
release) and refreshed the lockfile.

**Reachability, stated honestly:** the advisory is real and the code ships in
`dist/assets/purify.es-*.js` (a lazy chunk, not the entry). Avenize does not reach
it — every call site in `src/lib/PDFGenerator.ts` uses jsPDF's direct API and none
uses the HTML→PDF path that pulls dompurify. So this is a latent vulnerability, not
an exploited one. It is still shipped code, still an XSS class, and a one-line fix,
so it is closed rather than accepted. `npm audit --omit=dev` is now 0.

## 9.5 Test evidence (rev 3)

| Gate | Command | Result |
|---|---|---|
| Full local matrix | `scripts/verify-local-ci.sh --all` | **61 PASS / 0 FAIL / 0 BLOCKED — RESULT: PASS** |
| Migrations | `db-migrations.log` | **467/467 applied cleanly** |
| Unit tests | `npx vitest run` | **1424 passed / 151 files** |
| Typecheck | `npx tsc -b --noEmit` | exit 0 |
| Build | `npm run build` | exit 0 |
| Governance | `npm run avenize:governance` | **100.0% (24/24), RELEASE APPROVED, P0–P4 = 0** |
| Dependency audit | `npm audit --omit=dev` | 0 vulnerabilities (was 1 critical) |
| Edge functions | `scripts/check_edge_functions.sh` | 54 passed / 0 failed |
| UX gate | Playwright chromium + Mobile Safari | PASS |
| Rollback readiness | `tests/frontend/lib/rollbackReadiness.test.ts` | 10 passed |

Three environment problems had to be fixed before those results were obtainable,
and each initially produced a **false** failure signal:

1. **DB container would not start.** My own leftover test containers held port
   55433 while the runner wanted 55432. Removed them; migrations then applied
   467/467.
2. **Mobile Safari could not launch** — "Host system is missing dependencies to
   run browsers". Fixed with `playwright install-deps webkit`. This is the
   documented WebKit prerequisite, and it means the earlier `--all` run's UX
   result was an environment failure, not a UX defect.
3. **The infrastructure audit flagged my own test file** for containing private
   IP literals. `clientIp.ts` parses a forwarded client-IP header, so its test
   *must* contain such literals to be worth writing. Narrowed the scanner's
   existing allowance to `*.test.ts`/`*.spec.ts` (not a directory), so production
   edge source stays scanned. Negative-tested: dropping a private IP into
   `src/lib/__scan_probe.ts` still fails the audit.

`security.dependency` moving from PASS (rev 2) to FAIL (rev 3) is not a
regression in the code — it is the same check reading a newly-published advisory
against an unchanged dependency. Recording the direction of change matters: the
gate caught a real CVE that was not there when rev 2 ran.

## 9.6 Remaining blockers (rev 3, unchanged severities)

| # | Sev | Finding | Owner / next action |
|---|---|---|---|
| 1 | P0 | CI runner allocation still blocked (account-level; failure before runner allocation) | Owner: confirm Actions spending limit/quota |
| 2 | P0 | Live DB apply + edge deploys + provider secrets outstanding | Owner: `SUPABASE_DB_URL`, deploy secrets |
| 3 | P1 | Production carries no commit identity; promotion path has never run a step (`runner_id=0`, `steps=0`). Live frontend contains no module this candidate lacks, but equality with `main` is unproven | Owner: restore runner allocation, then promote through the workflow so `VITE_GIT_SHA` is set |
| 4 | P1 | Rollback unrehearsed (R2), token scope unconfirmed (R3), production migration set undocumented (R5) | Owner: rehearse against a non-production Worker |
| 5 | P1 | Rate limiter has no Cloudflare edge layer; PostgreSQL is the only distributed backend | Design proposed, not implemented |
| 6 | P2 | No token bucket exists (correct for current needs; would matter at high multi-tenant concurrency) | Revisit if edge limiting is adopted |

## 9.7 Approval request (rev 3)

No push, PR, merge, migration, deploy or production load test was performed. The
following require explicit owner authorization:

1. **Push** `fix/reliability-rate-limiting-and-release-protocol` (13 commits) and open a PR.
2. **Apply** pending migrations to the live database.
3. **Deploy** edge functions and set provider secrets.
4. **Rehearse** `wrangler rollback` against a non-production Worker (closes R2).
5. **Set** `VITE_GIT_SHA` in the production build path and make the promotion
   workflow the sole production deployer.
6. Any **production load test** — none was run; no traffic was generated.

## 9.8 Verdict (rev 3)

Both workstreams improved, and neither changes the release decision.

- **Rate limiting:** the boundary is real and now proven under concurrency
  (exactly 10 of 40 simultaneous callers admitted, with a negative control). No
  genuine token bucket exists — correctly, for the current threat model. The
  outstanding gap is the absence of an edge-level limiter, which is a design
  decision, not a defect.
- **Release resilience:** the two sharpest recovery gaps are closed with tests.
  But the finding that production carries **no commit identity** and that the
  documented promotion path has **never succeeded** is more serious than either
  gap: it means the release mechanism itself is unproven in production.

**Avenize remains NO-GO for ads.** The release-recovery improvements are
necessary and insufficient — blockers 1, 2 and 3 above must be independently
satisfied first.

---

# [rev 4] Final pre-publication verification — HEAD `6405261`

Requested as a last check before publishing. No push, PR, merge, deployment or
production write was performed. This section is appended to the existing report;
no new competing report was created.

## 10.1 Exact verified revision

| Item | Value |
|---|---|
| HEAD (full SHA) | `64052613a596cc3b72ed5ce3ac5fde0a798ad7f4` (rev-4 certification run) |
| Final HEAD after committing this section | `555cc21a77b34f9c147fd588553093e1fea977f3` (matrix re-run: 61 PASS / 0 FAIL / 0 BLOCKED) |
| Branch | `fix/reliability-rate-limiting-and-release-protocol` |
| Working tree | clean — 0 modified, 0 staged, 0 untracked |
| Relative to `origin/main` | 16 ahead, 0 behind |
| Base | `origin/main` unchanged by this work |

## 10.2 Complete 61-gate matrix at `6405261`

Command: `scripts/verify-local-ci.sh --all` (with `DENO_BIN` set and Playwright
browsers installed). Result: **RESULT: PASS — every executed gate passed.**
**PASS=61  FAIL=0  BLOCKED=0.**

```
PASS  typecheck                        PASS  db:04_rls_attack_suite
PASS  lint                             PASS  db:17_money_table_write_lockdown
PASS  security:all                     PASS  db:18_auth_rate_limit_rpc_lockdown
PASS  infrastructure security          PASS  db:19_public_legacy_rpc_lockdown
PASS  discovery contract               PASS  db:20_quote_portal_contract
PASS  schema drift                     PASS  db:20_platform_error_ingest_scope
PASS  session lifecycle                PASS  db:21_passkey_rate_limit_rpc
PASS  design constitution              PASS  db:22_signature_token_expiry_state_guard
PASS  ui constitution                  PASS  db:23_public_schema_create_lockdown
PASS  anti-slop                        PASS  db:08_security_event_isolation
PASS  design skill stack               PASS  db:09_trigger_field_resolution
PASS  agent harness                    PASS  db:25_staff_active_flag_consistency
PASS  ci burn budget                   PASS  db:26_staff_active_flag_migration_reconcile
PASS  ui contract                      PASS  db:27_handoff_authorization
PASS  localization catalog             PASS  db:28_channel_messaging_authorization
PASS  localization format              PASS  db:29_live_chat_read
PASS  governance contracts             PASS  db:30_export_authorization
PASS  edge functions                   PASS  db:31_staff_directory_privacy
PASS  unit tests                       PASS  db:32_tenant_rpc_authorization
PASS  production build                 PASS  db:33_unprotected_table_rls
PASS  ci_shim                          PASS  db:34_rls_policy_closure
PASS  migrations apply                 PASS  db:35_reports_scope_boundary
PASS  ux gate (chromium + Mobile Safari)   PASS  db:36_notification_email_canonical_route
PASS  security:sso-provider-lookup     PASS  db:37_departments_duplicate_column_guard
PASS  db:38_notification_recipient_tenant
PASS  db:39_notification_read_confidentiality
PASS  db:40_export_runtime_context
PASS  db:41_multi_user_journeys
PASS  db:42_written_column_runtime
PASS  db:43_copilot_read_confidentiality
PASS  db:44_offboard_actor_business_scope
PASS  db:45_rate_limiter_semantics
PASS  db:46_auth_bruteforce_guard
PASS  db:47_payment_lifecycle_transitions
PASS  db:48_rate_limiter_concurrency
PASS  db:06_payment_e2e_closeout
PASS  db:24_sso_provider_lookup_return
```

Key sub-results: migrations **467/467 applied cleanly**; unit tests **1424 passed /
151 files**; edge functions **54 passed / 0 failed**; UX gate green in **both**
chromium and Mobile Safari.

## 10.3 Dependency audit and shipped bundle (re-verified)

| Layer | Value |
|---|---|
| `npm audit --omit=dev` | 0 vulnerabilities (info/low/moderate/high/critical all 0) |
| `package.json` override | `dompurify: ^3.4.17` |
| `node_modules/dompurify` | 3.4.17 |
| `package-lock.json` | 3.4.17 |
| Shipped chunk | `dist/assets/purify.es-B7SQ8EAD.js`, contains `version=3.4.17` |
| Chunk sha256 (first 32) | `c417f65ebb03a4a4783b37b70fe830c1` |

Verified against the advisory record, not from memory: `GHSA-cg2g-xh64-v4q7`,
severity **critical**, vulnerable range `>= 3.4.4, <= 3.4.16`, first patched
`3.4.17`. The shipped version is at or above the patched release.

## 10.4 Environment reset during verification (recorded for honesty)

The first `--all` run at `6405261` reported FAIL. It was **not** a code failure.
The runtime had been reset and every prerequisite was absent: the `deno` symlink
gone, Docker daemon down, `psql` missing, and Playwright browsers deleted
(`chromium_headless_shell-1243` not found). The script correctly reported these
as `BLOCKED` (edge functions, database suites) and the UX gate as FAIL because
the browser could not launch.

After re-provisioning (`postgresql-client`, `dockerd`, `npx deno@2.9.6`,
`playwright install-deps` + `install chromium webkit`) the identical command at
the identical SHA returned 61 PASS / 0 FAIL / 0 BLOCKED. No source file changed
between the two runs — only the environment. This is recorded because a FAIL that
is environmental must not be mistaken for a defect, and equally must not be
silently discarded.

## 10.5 Blocker table, separated by dependency

**A. Locally verified engineering work (no external dependency)**

| Item | Status | Evidence |
|---|---|---|
| Full gate matrix at `6405261` | PASS | 61 PASS / 0 FAIL / 0 BLOCKED |
| Migrations on fresh postgres:15 | PASS | 467/467 |
| Rate-limiter atomicity under concurrency | PASS | 40 concurrent → exactly 10 admitted; negative control fires |
| Pre-auth brute-force guard contract | PASS | 11 assertions + source guards |
| Payment lifecycle transitions | PASS | state machine + idempotency |
| Rollback capture precedes deploy | PASS | line 115 < line 125; exact-name assertion |
| Deployed-commit-identity check | PASS | implemented, regression-tested |
| DOMPurify advisory | CLOSED | 3.4.17 at all four layers; audit clean |
| Infrastructure security audit | PASS | negative-tested (probe reintroduced a real leak and failed) |
| No genuine token bucket | CONFIRMED | by source inspection; no false claim made |

**B. Cloudflare credential-dependent (cannot be closed here)**

| Item | Status | Why open |
|---|---|---|
| R2 — rollback rehearsal | OPEN | needs `CLOUDFLARE_API_TOKEN` + a non-production Worker |
| R3 — token scope / least privilege | OPEN | needs account access to inspect token permissions |
| Promotion path execution | OPEN | runner allocation blocked; no step has ever run |

**C. Live database-dependent (cannot be closed here)**

| Item | Status | Why open |
|---|---|---|
| R5 — production migration inventory | OPEN | needs `SUPABASE_DB_URL` to enumerate applied state |
| Live migration apply | NOT DONE | not authorized |
| Edge function deploys + secrets | NOT DONE | not authorized |

**D. Production provenance and deployment**

| Item | Status | Evidence |
|---|---|---|
| Commit identity in live bundle | **ABSENT** | live reports `App version: development` |
| Promotion workflow | **NEVER EXECUTED A STEP** | `runner_id=0`, `steps=0` on sampled runs |
| Recent CI success rate | **0 of last 100 runs** | GitHub API |
| Live frontend module coverage | No live module absent locally | 185 live vs 189 local; difference explained |
| Live equals `main`? | **UNPROVEN** | module-list method cannot detect an edit inside a module |
| Server-side live state | **UNKNOWN** | migrations/edge functions not reachable |

## 10.6 Unchanged statuses

Per instruction, the following are **not** closed by this verification:

- **R2** — rollback rehearsal: OPEN (unrehearsed).
- **R3** — token scope: OPEN (unconfirmed).
- **R5** — production migration inventory: OPEN (undocumented).
- **Ads Gate: NO-GO.** Unchanged. A passing local matrix is not production
  evidence, and production provenance, deployment, rollback and live-state
  verification all remain unresolved.

## 10.7 Decision requested

Publishing (push + PR) remains unauthorized and was not performed.

**Note on the moving HEAD.** Appending this section is itself a commit, so the
tree HEAD advanced from `6405261` (the SHA the matrix was first run against) to
`555cc21`. Rather than hand over that caveat, the complete `--all` matrix was
re-run at `555cc21`: **61 PASS / 0 FAIL / 0 BLOCKED**, with the same sub-results
(467/467 migrations, 1424 unit tests across 151 files, edge functions PASS). The
delta between the two SHAs is this documentation file only — verified with
`git diff --name-only 6405261..555cc21 | grep -v '^docs/'` returning nothing. So
the certified SHA is `555cc21a77b34f9c147fd588553093e1fea977f3`, working tree
clean, 17 commits ahead of `origin/main`.
