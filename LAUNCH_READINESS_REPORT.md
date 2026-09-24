# Avenize — Launch-Readiness Report

**Date:** 2026-09-23
**Mode:** BUILD → LAUNCH. This report closes the validation phase; it does not open a new build phase.
**Verdict:** 🔴 **Launch is blocked by ONE external security-configuration defect (Cloudflare). Application code is launch-ready.**

---

## 1. The one blocker

### Cloudflare is challenging 100% of production traffic — including the auth hook that signup depends on

`avenize.com` and `app.avenize.com` sit behind a Cloudflare custom domain
(`wrangler.jsonc` → Worker `avenize`, `run_worker_first: ["/*", "!/assets/*"]`).
Cloudflare's edge is terminating **every** request with a managed Turnstile
challenge before the Worker runs. This is not an application defect and it
cannot be fixed in the repository.

**Evidence — the challenge is path-blind and UA-blind:**

| Path | Result |
|---|---|
| `/` `/pricing` `/login` `/signup` `/terms` `/download/` | `403 cf-mitigated: challenge` |
| `/assets/index-CEaKOQEk.js` `/sitemap.xml` `/manifest.json` | `403 cf-mitigated: challenge` |
| `/robots.txt` `/favicon.ico` | `200` (Cloudflare's challenge-exempt list) |
| `/` with a desktop Chrome User-Agent | `403` (not a bot-UA rule) |

**Evidence — the challenge never resolves for a real browser either.** In a real
browser session the Turnstile widget was solved ("Verification successful.
Waiting for avenize.com to respond") and the page then still stalled on
`Enable JavaScript and cookies to continue`. So this is not merely a
curl-vs-browser artifact — a genuine visitor is affected.

**Evidence — the same build is reachable elsewhere.** `fabric-eta.vercel.app`
serves the identical deployment (`/assets/index-CEaKOQEk.js`, same `G-Y3Z19CEEP8`)
and returns `200` for `/`, `/pricing`, `/robots.txt`. The application is healthy;
the Cloudflare edge rule is what is broken.

### Why this is a **launch** blocker, not a cosmetic one

The **auth hook that fires on signup calls `avenize.com`**. Signup therefore
fails with a server error, not a validation error:

```
POST https://kgsgqvatyleetyquffya.supabase.co/auth/v1/signup
→ 500  "Unexpected status code returned from hook: 403"
```

And the 403 at the hook target is the Cloudflare challenge, not the function's
own auth layer:

| Host | `/functions/v1/email-service` |
|---|---|
| `avenize.com` | `403` + `cf-mitigated: challenge` |
| `kgsgqvatyleetyquffya.supabase.co` (no Cloudflare in path) | `401` — the real function, its auth layer reached correctly |

**So the same root cause produces both symptoms:** Cloudflare challenges the
domain → the Supabase auth hook points at that domain → every new signup dies at
the first step of the journey. **No new user can currently create an account on
production.**

### The fix (Cloudflare dashboard — owner action, ~5 minutes)

Classify this as **external dependency / infrastructure**, exactly as the
directive requires — fix the configuration, not the application.

1. **Cloudflare → avenize.com → Security → WAF → Custom rules.** Find the rule
   issuing the challenge (most likely a "Managed Challenge" / "Under Attack
   Mode" toggle, or a rule matching `/*`). Either disable it or add a bypass for
   the auth-hook path and for the app itself.
2. **Check for "Under Attack Mode"** (Security → Settings) — if enabled, it
   challenges `/*` indiscriminately, which matches this signature exactly.
3. **Turnstile widget binding** — confirm the widget is bound to the hosts you
   intend, not site-wide.
4. Verify: `curl -sI https://avenize.com/` should return `200`, not
   `403 cf-mitigated: challenge`.
5. Then re-run signup — the hook will receive `401`/`200` instead of the
   challenge, and account creation completes.

**Why I did not fix it directly:** no Cloudflare credentials exist in this
environment (`env` has no `CLOUDFLARE_*`/`CF_*`; `wrangler whoami` blocks on
interactive login). This requires the account holder's dashboard access.

### Secondary blocker discovered underneath it

Once the challenge stops masking auth, signup will hit the next wall:
`over_email_send_rate_limit` (`429`). Supabase is configured
`mailer_autoconfirm: false` (email confirmation required), so every signup sends
mail through a provider that is currently rate-limited or unconfigured.

**Fix (Supabase dashboard):** confirm the SMTP provider / Raise the Auth email
rate limit, and ensure `email-service` has `RESEND_API_KEY` + `EMAIL_FROM`.

---

## 2. Critical launch journey — step-by-step

Legend, exactly per the directive: **PASS — verified** · **FAIL — code fix
required** · **BLOCKED — external/infrastructure** · **NOT TESTED — requires a
real user/device/account.**

| # | Journey step | Status | Basis |
|---|---|---|---|
| 1 | Landing page | **PASS — verified** | Rendered live on `fabric-eta.vercel.app`; full content, nav, consent banner, pricing anchor |
| 2 | Signup (form) | **PASS — verified** | Form renders live with all 6 fields, password-strength meter, OAuth buttons, Terms/Privacy links |
| 3 | Signup (submit) | **BLOCKED — external** | `500 hook returned 403` — Cloudflare challenge on the hook target. Reproduced 3× |
| 4 | Business creation | **BLOCKED — external** | Cannot be reached; depends on step 3. RPC `create_business_and_owner` **exists live** and is correctly auth-gated (`42501`) |
| 5 | Onboarding | **BLOCKED — external** | Requires an authenticated session from step 3 |
| 6 | Dashboard | **BLOCKED — external** | Requires a session. `business_brain`, `current_metrics`, `open_recommendations` all **exist live** and are correctly gated |
| 7 | CRM / lead action | **NOT TESTED** | Requires a session; route + module gate exist |
| 8 | Trial / activation | **NOT TESTED** | `/app/trial-activation` route exists; no assertions without a session |
| 9 | Pricing | **PASS — verified** | `get_pricing_tiers()` returns live canonical tiers with real kobo prices (Starter ₦15,000/₦150,000 etc.), `founding_label: "2026 Founding Pricing"` |
| 10 | Checkout | **BLOCKED — external** | `subscription-checkout` + `subscription-management` **deployed live** (`401` auth-gated, not `404`) but unreachable for a real user while the challenge stands |
| 11 | Successful payment | **NOT TESTED** | Requires a session + control of a real transaction; directive forbids a speculative charge |
| 12 | Entitlement | **NOT TESTED** | Chain exists; no live assertion possible |
| 13 | Return to application | **BLOCKED — external** | Same challenge |
| 14 | Paid feature access | **NOT TESTED** | Requires steps 11–13 |
| 15 | Analytics attribution | **NOT TESTED** | `record_analytics_event` **exists live**, correctly gated (`42501`); `gtag` present in the served bundle |

**Tally: 3 PASS · 0 FAIL (code) · 6 BLOCKED (all one external cause) · 6 NOT TESTED (all gated behind it).**

**Zero application-code failures.** Every blocked/failed step traces to the
single Cloudflare defect. That is the important result: **there is no code fix
to make on the critical path.**

---

## 3. What this means for launch

The blocker is a ~5-minute Cloudflare configuration change. Once the challenge
is removed, steps 3–15 become testable, and the remaining work is verification,
not development. The server-side pieces the journey depends on are **already
deployed and correctly gated** (verified live, not inferred):

```
create_business_and_owner   EXISTS  auth-gated 42501
resolve_current_user_context EXISTS auth-gated 42501
can_access_module           EXISTS  auth-gated 42501
business_brain              EXISTS  auth-gated 42501
current_metrics             EXISTS  auth-gated 42501
open_recommendations        EXISTS  auth-gated 42501
check_auth_rate_limit       EXISTS  returns {"allowed":true,...}
record_analytics_event      EXISTS  auth-gated 42501
get_pricing_tiers           EXISTS  returns live tiers
subscription-checkout       DEPLOYED 401
subscription-management     DEPLOYED 401
email-service               DEPLOYED 401
ask-avenize                 DEPLOYED 401
paystack-verify             DEPLOYED 401
paystack-webhook            DEPLOYED 401
api-gateway                 DEPLOYED 405 (method guard)
```

This is materially better than the historical `240 ok / 213 missing` baseline
recorded in prior sessions — the live database has moved forward substantially.

**Method note:** an earlier pass in this session reported 6 of these RPCs as
"MISSING". That was the documented `PGRST202` false negative — probing with `{}`
returns "not found" even for functions that exist. Re-probing with real
parameter names returned `42501 permission denied`, which proves existence and
correct anon revocation. **The corrected result is the one above.**

---

## 4. PR disposition

| PR | Branch | Head | State | Action taken |
|---|---|---|---|---|
| **#147** | `fix/consent-persistence` | `0ddc6121` | open · draft · unmerged | **Untouched.** Completed work intact, no added scope |
| **#149** | `fix/ga4-funnel-events` | `319d47c7` (was `a18f8650`) | open · draft · unmerged | **Rebased** onto `0ddc6121`. Delta still exactly 5 files / +140/−1. Gates re-run: tsc 0, **887/887**, build 0, design PASS, pricing HOLDS |
| **#142** | `fix/attendance-clockout-single-writer` | `ee38f646` | open · draft · unmerged | **Untouched.** The journey did not demonstrate its attendance fix is required |
| **#146** | — | `19b52532` | closed | **Not reopened** |
| **#148** | — | `5e952d9e` | open · draft | Untouched |

No autonomous merges. All PRs remain draft as instructed.

**#149 rebase detail:** the push initially failed with `stale info` — the known
remote-credential-rotation issue. Resolved by refreshing the token in the remote
URL and pushing an explicit refspec (`HEAD:refs/heads/fix/ga4-funnel-events`).

---

## 5. Remaining issues — classified

Per the directive, each is exactly one of: **launch blocker** · **post-launch
fix** · **external dependency** · **enhancement**.

| Issue | Classification |
|---|---|
| Cloudflare challenges 100% of production traffic → signup impossible | **LAUNCH BLOCKER (external dependency)** |
| Supabase auth email rate limit / mailer not confirmed | **LAUNCH BLOCKER (external dependency)** — surfaces once #1 is cleared |
| GitHub Actions executes 0 steps, no runner assigned | **EXTERNAL DEPENDENCY** — unrelated to repo; Dependabot runs prove it's an account-level allowance, not a workflow defect |
| Email rail unverified end-to-end (Resend keys) | **POST-LAUNCH FIX** — queued in the ledger; does not block signup |
| Paid-feature entitlement chain unverified live | **POST-LAUNCH FIX** — needs one real successful payment |
| Analytics attribution unverified live | **POST-LAUNCH FIX** — needs a real session |
| Mobile real-device verification (iOS/Android) | **NOT TESTED** — needs physical devices; simulator builds are not evidence |
| Consent withdrawal affordance (#147) | **POST-LAUNCH FIX** — fix is complete and tested, awaiting merge decision |
| #149 GA4 SPA/trial funnel events | **POST-LAUNCH FIX** — rebased and green, awaiting merge decision |
| #142 attendance clock-out | **POST-LAUNCH FIX** — not shown to block the launch journey |
| Referrals · public API · marketplace · SLA commitments | **ENHANCEMENT** — never approved for current product (`FUTURE_NOT_CURRENT`) |

---

## 6. Exact next action

**Owner, 5 minutes, Cloudflare dashboard:** disable the site-wide challenge /
Under Attack Mode on `avenize.com`, then verify
`curl -sI https://avenize.com/` returns `200`.

**Owner, 2 minutes, Supabase dashboard:** confirm the Auth mailer + raise the
email send rate limit.

Then I can complete the live journey test against production — which is
verification work, not development. I am not starting another build phase and I
am not expanding any checklist while these two items are outstanding.

---

## 7. Honest limitations of this report

- The journey was executed against `fabric-eta.vercel.app` (same build, reachable)
  and against the live Supabase backend directly. It was **not** executed through
  `avenize.com`, because that host is the blocker under investigation.
- Steps 7–8, 11–12, 14–15 are **NOT TESTED**, not "passing". I did not infer
  success from the existence of routes or functions.
- No production payment was attempted. The directive forbids a speculative
  charge, and no legitimate reason existed to move money to prove a code path
  that is currently unreachable anyway.
- Test resources created during probing are limited to two attempted signups
  (`openhands.launch.test+probe*@gmail.com`) that **failed at the hook** and were
  therefore never persisted — confirmed by `invalid_credentials` on sign-in.
  No production user data was modified.
