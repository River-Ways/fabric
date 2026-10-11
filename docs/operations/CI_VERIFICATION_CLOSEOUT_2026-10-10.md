# CI verification closeout — zero-cost route

**Date:** 2026-10-10
**Owner:** CTO
**Status:** runners BLOCKED (account-level) · local verification route established ·
PRs #440 and #442 fixed and verified locally

## 1. Root cause (evidence, not inference)

GitHub-hosted runners are not being allocated for this repository. Every job of
every workflow fails in ~3–6s with **`runner_id: 0`, `runner_name: ""`,
`steps: []`** — the failure happens *before* runner allocation. A job that ran
zero steps never executed the repository's code, so its red conclusion is **not
a test result**; it must never be read as a passing or failing check.

The proved cause is an exhausted GitHub Free included Actions allowance
(2,000/2,000 minutes) with a $0 spending limit — see
`CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md` for the allocation measurement, the
corrected onset (2026-10-02T17:59:11Z→2026-10-03), and the note that Dependabot
runs still allocate because Dependabot does not count against, or respect,
Actions policy/disablement — so its survival is *expected*, not a
counter-example. The repository-side causes were ruled out with a zero-`uses:`
probe workflow that still failed `runner_id=0`.

Re-confirmed this session: a fresh `runner-probe.yml` dispatch still returns
`runner_id=0`, `steps=0`.

**This is an account-level condition. No repository edit restores allocation.**

## 2. What a repository change can and cannot do

| Action | Possible from the repo? |
|---|---|
| Restore GitHub-hosted minutes before the allowance resets | No |
| Change account billing / spending limit | No (owner action; and not desired — the goal is $0) |
| Register a self-hosted runner | No — GitHub generates a short-lived token in repo Settings; a machine must stay online |
| **Run the same gates locally and record real evidence** | **Yes** (this document + `scripts/verify-local-ci.sh`) |
| Reduce avoidable scheduled burn so the allowance is not re-exhausted | Yes (PR #442) |

The user noted Avenize has been deployed before *without* registering a
self-hosted runner. That is correct: production is GitHub → **Cloudflare
Worker** → Supabase, and Vercel is a legacy, disabled path
(`scripts/vercel-ignore-command.mjs` exits 0 = skip). The frontend deploy is a
different lane from Actions and is **not** gated by Actions quota.

## 3. How Avenize is actually deployed, and what is unverified

- **Serving path:** Cloudflare Worker (`cloudflare/worker.ts`) serving `dist/`
  at `avenize.com` + `app.avenize.com` (see `wrangler.jsonc`).
- **Promotion:** manual by policy (`cloudflare-production.yml` is
  `workflow_dispatch` + typed `PROMOTE`), which currently needs the Actions
  runner that is unavailable — a real dependency to record, not to paper over.
- **Last commit known to be *built and published* by the Cloudflare build
  lane:** `8572d7f` (main). The Actions CI gates for it never executed
  (`runner_id=0`), so **CI was never green for it — it was never run**, which is
  distinct from "it failed".
- **Unverified because of the outage:** every CI job (typecheck, lint, unit,
  database/RLS, design/UI constitution, localization, edge-function typecheck,
  UX/Lighthouse). These are now verified locally below.

## 4. The zero-cost verification route

`scripts/verify-local-ci.sh` runs the **exact commands** `.github/workflows/ci.yml`
runs, captures one log per gate in `.artifacts/local-ci/`, and prints a single
PASS/FAIL/SKIP/BLOCKED table. A missing prerequisite is reported **BLOCKED with
a reason** — never PASS. It does not weaken any gate.

```
scripts/verify-local-ci.sh --all      # source + unit + build + DB + UX
scripts/verify-local-ci.sh            # source + unit + build only
scripts/verify-local-ci.sh --quick    # source gates only
```

## 5. Results for this branch (real evidence)

`scripts/verify-local-ci.sh --all` on commit `c562bc9` — **28 PASS, 1 BLOCKED,
0 FAIL** (logs in `.artifacts/local-ci/`):

| Gate | Status | Evidence |
|---|---|---|
| typecheck | PASS | `tsc -b --force` exit 0 |
| lint | PASS | warnings only (pre-existing) |
| security:all | PASS | ASAL-5 secret scan (580 files) + static gate |
| schema drift | PASS | 0 unbacked frontend references |
| session lifecycle | PASS | argument-less `signOut()` contract holds |
| design constitution | PASS | hex 594 vs baseline 1175, slop 0 |
| ui constitution | PASS | R1–R5 |
| anti-slop | PASS | 421 runtime files, 0 prohibited patterns |
| design skill stack | PASS | — |
| agent harness | PASS | — |
| ci burn budget | PASS | 5.1 scheduled runs/day, within budget |
| ui contract | PASS | 7/7 persistent-taskbar contracts |
| localization catalog / format | PASS | — |
| governance contracts | PASS | **RELEASE APPROVED** (8/9; contract determinism now green) |
| unit tests | PASS | **1232/1232** (126 files) |
| production build | PASS | vite build clean + domain normalize + social metadata |
| DB: ci_shim | PASS | bare-postgres Supabase surface |
| DB: migrations apply | PASS | **436/436 clean** on a fresh postgres:15 |
| DB: 04_rls_attack_suite | PASS | cross-tenant RPC denied |
| DB: 17_money_table_write_lockdown | PASS | — |
| DB: 18_auth_rate_limit_rpc_lockdown | PASS | — |
| DB: 19_public_legacy_rpc_lockdown | PASS | 2 legacy RPCs present, not browser-callable |
| DB: 20_quote_portal_contract | PASS | — |
| DB: 21_passkey_rate_limit_rpc | PASS | — |
| DB: 06_payment_e2e_closeout | PASS | — |
| DB: 08_security_event_isolation | PASS | ALL CHECKS PASSED |
| DB: 09_trigger_field_resolution | PASS | ALL CHECKS PASSED |
| UX gate (chromium + Mobile Safari) | PASS | **58 passed / 52 skipped** |
| edge functions | BLOCKED | deno not installed locally (CI installs denoland/setup-deno@v2) |

The `schema "net" does not exist` lines in the DB logs are expected on bare
postgres (pg_net absent); the suites still assert their contracts.

## 6. Defects found and fixed by this route

1. **`tests/database/19_public_legacy_rpc_lockdown.sql`** asserted a legacy RPC
   exists that **no migration creates** — it failed a fresh replay. Fixed to
   assert the privilege contract and skip absent functions.
2. **`supabase/contract/production_contract.json` was stale on main** —
   `check_contract_manifest_deterministic` (regenerate → must be no diff) failed.
   Regenerated determination.
3. **PR #440's new keyboard-focus UX test failed on Mobile Safari** (passed on
   chromium): asserting `:focus-visible` after a bare Tab is unreliable in
   WebKit. Fixed to prime focus with a body click, matching the existing
   browser-agnostic `keyboard-navigation.spec.ts`.

## 7. Live production verification (separate from repository checks)

Probed independently of any CI:

| Target | Result |
|---|---|
| `https://avenize.com/` | HTTP **403**, `cf-mitigated: challenge`, `server: cloudflare` |
| `https://app.avenize.com/` | HTTP **403**, `cf-mitigated: challenge` |
| `https://avenize.com/sitemap.xml` | HTTP **403** |
| `https://avenize.com/robots.txt` | HTTP 200, but the body is **Cloudflare's managed content-signals policy**, not the repository's `public/robots.txt` |
| Browser attempt | Turnstile "Verify you are human" interstitial; a real click does not clear it for an automated client |

DNS and TLS are healthy (Cloudflare anycast, HTTP/2 terminates). The blocker is
a **Cloudflare managed challenge on the application hosts**, plus Cloudflare's
managed robots.txt overriding the repo file. Both are **operator actions in the
Cloudflare dashboard** — not repository defects, and not changeable from a
commit. Consequence: the marketing site, the app, and crawler paths cannot be
browser-verified end-to-end from here, and the challenge is a real launch risk
(users hit an interstitial, and crawlers see 403).

**Status: BLOCKED** — exact cause and next action recorded in §8.

## 8. Remaining blockers (exact external dependencies)

| Blocker | Exact cause | Next action (owner) |
|---|---|---|
| Runners unallocated | Actions allowance exhausted, $0 cap | Wait for billing-cycle reset, or add a payment method, or register a self-hosted runner (Settings → Actions → Runners) |
| `deno` absent locally | not installed in this environment | CI installs deno, so this gate runs there once runners return; locally it reports BLOCKED |
| Live production end-to-end | Cloudflare managed challenge (`cf-mitigated: challenge`) returns 403 on `/`, `/app/*` | Cloudflare dashboard → WAF/Bot → exclude app hosts from the managed challenge |
| Live Supabase apply / edge deploys / payment smoke | `SUPABASE_DB_URL`, `SUPABASE_ACCESS_TOKEN`, `PAYSTACK_SECRET_KEY`, `RESEND_API_KEY` not present | Apply migrations + deploy edge functions once credentials are supplied |

None of these are repository defects, and none are closed by writing a report.

---

# Final reconciliation — 2026-10-11 (codebase closeout)

**Scope:** every code-addressable item in the final closeout mandate. Payment
work excluded per the mandate. iOS/Android device acceptance excluded.

## A. Authoritative issue ledger

| # | Issue | Root cause | Severity | Fix | Verification | Status |
|---|---|---|---|---|---|---|
| 1 | Cookie-consent accent fails WCAG AA | "Accept All" (`#1B6FE0`, 12px → 3.6:1) and "Learn more" (14px → 4.05:1) on white | high (a11y, public) | `#155BB4` (6.59:1) / `#1247A0`; same in `NotFound.tsx` | axe clean in chromium + Mobile Safari; `publicContrastContract.test.ts` | **fixed + verified** |
| 2 | `npm test` crash (exit 127 / "Cannot read … 'config'") | `playwright test` collected vitest `tests/**/*.test.ts` | medium | `testIgnore` for vitest specs; narrow `testDir` | Playwright lists 191 tests; vitest runs independently | **fixed + verified** |
| 3 | NGN hardcoded in generic money | `formatNaira` ignored active workspace currency | medium | delegate to `formatCurrency`; preserve `''` for 0/null | currency guard in `featureDiscovery.test.ts` | **fixed + verified** |
| 4 | 58 dead identifiers | 45 unused imports + 13 dead locals/effects (`useDbState` probe, dead `get_my_channels` effect in Automations, superseded `EVENT_OPTIONS`/`SCHEDULE_OPTIONS`, unused `runAutomation`, `formatCurrencyValue`, `dependencyTasks`, `selectedContacts`) | low | removed (all zero-reference, story-by-story) | oxlint **0 unused vars**; tsc 0; 1240 unit tests | **fixed + verified** |
| 5 | Contract manifest stale | dropping the dead `get_my_channels` reference invalidated the committed manifest | medium (release gate) | regenerated deterministically | `supabase.contract.deterministic` PASS | **fixed + verified** |
| 6 | Stale redesign gate + NGN sample | `check_redesign_closeout.mjs` matched retired copy; `RepresentationEngine` sample | low | gate updated; token-aware sample | `avenize:redesign:check`, `design:sweep` PASS | **fixed + verified** |
| 7 | Security-header source unguarded | header checks read the retired Vercel stub | medium | PR #435 owns the audit fix; added a non-overlapping guard pinning `cloudflare/worker.ts` as source and `vercel.json` fail-closed | `security-headers-source.test.ts` | **fixed + verified** |
| 8 | CI runners unallocated | account-level Actions allowance exhausted ($0 cap) | **critical (release gate)** | none possible from the repo | `runner_id=0`, `steps=0` (upstream of content) | **externally blocked** |
| 9 | Production browser access | Cloudflare managed challenge (`cf-mitigated: challenge`) on app hosts | **critical (release gate)** | none possible from the repo | `curl` → 403 + challenge; managed `robots.txt` overrides repo file | **externally blocked** |

## B. Reconciliation (no duplicate fixes)

- `origin/main` fast-forwarded to `1a7cfb36`. Superseded work dropped rather
  than re-landed: `tests/database/19_public_legacy_rpc_lockdown.sql` (fixed by
  #444); `scripts/security_launch_audit.py` header-source edit (owned by #435,
  recovered in #451). Kept only the non-overlapping `security-headers-source`
  regression guard.
- **Open PR queue: 0.** All of #445–#452 are merged.

## C. Verification — merged main `1a7cfb36`

`scripts/verify-local-ci.sh --all` — **30 gates, all PASS, 0 FAIL, 0 BLOCKED**
(logs in `.artifacts/local-ci/`):

typecheck · lint · security:all · schema drift · session lifecycle · design
constitution · ui constitution · anti-slop · design skill stack · agent harness
· ci burn budget · ui contract · localization catalog · localization format ·
governance contracts · **edge functions (35 typed)** · **unit tests 1240/1240
(128 files)** · production build · ci_shim · **migrations apply** · DB suites
04/17/18/19/20/21/06/08/09 · **UX gate (chromium + Mobile Safari)**.

Supplementary: `avenize:governance` → **COMPLIANCE 100% (9/9), RELEASE
APPROVED, P0–P4 = 0**; `avenize:security-audit` → 0 FAIL; `security:asal5` +
`security:secrets` PASS.

*Note:* the committed `.artifacts/local-ci/summary.tsv` is a stale record from
an earlier run. The live run on `1a7cfb36` is the 30-PASS table above; the file
is regenerated by each run and is not a certification.

## D. Closeout decision

**Codebase verified** — local + deploy-path gates are green on merged main and
no known critical/high code defect is open. This is **not** a claim that
Avenize is production-ready or ads-ready: that requires the external gates in
§8 (runner allocation, Cloudflare challenge removal) plus the separate client
payment and conversion gates. Nothing here fabricates a successful workflow
run — GitHub Actions still reports red because no runner is allocated, which is
an account condition, not a code signal.
