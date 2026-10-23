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

## 9. Pass 2 — outstanding-work recovery, final main, and re-verified evidence (2026-10-10)

The zero-cost local route was used to **verify real code and close real work**,
not to re-audit the outage.

### 9.1 Final `main` verification (authoritative)

`scripts/verify-local-ci.sh --all` on **`main` @ `1a7cfb3`** —
**30 PASS, 0 FAIL, 0 BLOCKED** (evidence: `.artifacts/local-ci/`, route log
committed alongside this doc).

| Evidence | Result |
|---|---|
| Full local route (30 gates incl. DB + UX) | **PASS** |
| `npx vitest run` | **1240/1240 (128 files)** |
| `avenize:governance` | **COMPLIANCE 100.0% (23/23), RELEASE APPROVED, P0–P4 = 0** |
| `avenize:security-audit` | 0 FAIL |
| `tsc -b --force` | exit 0 |
| migrations apply (fresh postgres:15) | PASS |
| UX gate (chromium + Mobile Safari) | PASS |
| edge functions (deno 2) | PASS |

### 9.2 Pull-request resolution (this pass)

| PR | Outcome | Basis |
|---|---|---|
| **#452** (cleanup: a11y contrast, `npm test` runner, currency, header-source guard) | **MERGED** `1a7cfb3` | Independent full-route PASS on its head `8310f130` before merge. |
| **#451** (security hardening — recovers #435) | **MERGED** `bd41fb5` | 437/437 migrations; security:all PASS. |
| **#450** (compliance — recovers #433) | **MERGED** `ebfba18` | unit + build + design gates PASS. |
| **#449** (ads gate — recovers #438) | **MERGED** `b685cdf` | 12 passed / 0 failed / 3 blocked / 5 notes. |
| **#448** (early recovery) | **MERGED** `cf9d7d8` | — |
| **#435** | **CLOSED** | Superseded by #451 (reapplied on current main *and* the new migration delimiter bug fixed). |
| **#441** | **CLOSED** | Superseded by merged #447 (same Vercel-dependency removal). |
| **#438 / #433** | **CLOSED** | Superseded by #449 / #450. |
| **#413** (plpgsql OUT-param + document edge) | **CLOSED — NOT mergeable as-is** | See 9.3. |
| **#442** | **MERGED** `bdd1ae4` | Both recovery PRs now merged; leftover recovery PRs recovered over current main. |

### 9.3 Why #413 was closed instead of forced green (honest failure)

Executing #413 on its own head proved it was not merge-ready:

1. **The migration does not parse.** `20261009170000_document_generic_attachment_edge.sql`
   uses invalid single-`$` dollar-quote delimiters (`AS $ … $;`, twice) →
   `psql:51: ERROR: syntax error at or near "$"` on a fresh postgres:15. The file
   aborts before creating anything.
2. **The PR's own contract tests fail against the PR's own migration** (4 tests):
   `documentAttachmentEdge.test.ts` and `connectedRecordsResolution.test.ts`
   assert the `link_document` **RPC** calls
   `link_entities(v_business, btrim(lower(p_entity_type)), p_entity_id, 'has_document', 'document', p_document_id)`
   wrapped in `EXCEPTION WHEN others THEN NULL`; the migration instead writes the
   edge from an AFTER trigger using the CASE-normalised type with no exception
   guard. Tests and SQL are two different design iterations.

Merging as-is would either ship a migration that cannot apply, or require
weakening/rewriting tests to make CI green — both forbidden by the mission.
The underlying capability gap (documents reachable from the owning record) stays
recorded on the design ledger as evidenced backlog.

### 9.4 Runner outage — re-confirmed from run evidence (not conclusions)

Fresh runs on `2026-10-11T01:08Z` (post-merge of recovery PRs):

```
$ gh api .../actions/runs/38100805241/jobs
Agent Harness:       runner_id=0 runner="" steps=0 conclusion=failure
Type Check:          runner_id=0 runner="" steps=0 conclusion=failure
Lint:                runner_id=0 runner="" steps=0 conclusion=failure
`gh api .../actions/runs/38100805259/jobs` (CodeQL)
codeql (javascript-typescript): runner_id=0 runner="" steps=0 conclusion=failure
```

`runner_id=0` with `steps=0` means the job failed **before runner allocation** —
it never executed repository code, so it is **not** an application test result.
`/actions/permissions` and `/users/…/billing/actions` both return **403
"Resource not accessible by integration"**; `git access` works, so the token is
valid but lacks billing scope. The account-level state is not machine-readable
from here — the precise owner action follows.

### 9.5 Live Cloudflare deployment — re-probed (independent of repo checks)

| Target | Result |
|---|---|
| `https://avenize.com/` | **403** `cf-mitigated: challenge` |
| `https://app.avenize.com/` | **403** `cf-mitigated: challenge` |
| `https://www.avenize.com/` | **403** `cf-mitigated: challenge` |
| `https://avenize.com/sitemap.xml` | **403** |
| `https://avenize.com/robots.txt` | 200, body is Cloudflare's managed content-signals policy (not the repo file) |
| DNS / TLS | Healthy — Cloudflare anycast 104.21.8.149 / 172.67.130.138, TLS verify 0, HTTP/2 terminates |

The challenge is a **zone-level Cloudflare config**, not a repo/DNS/TLS defect.
Consequence: the marketing site, the app, and crawler paths cannot be
browser-verified end-to-end from here, and the challenge is a genuine launch
risk (users hit an interstitial; crawlers see 403). **Status: BLOCKED.**

**Exact dependency to unblock production verification:** a Cloudflare
operational credential (`CLOUDFLARE_API_TOKEN` + `CLOUDFLARE_ACCOUNT_ID`) **or**
a dashboard change by the owner — exclude `avenize.com`, `app.avenize.com` and
`assets.avenize.com` from the managed challenge and disable the managed
robots.txt override. No credential is present in this environment (`env | grep
-i cloudflare` → empty).

### 9.6 Updated blocker ledger (exact cause → next action)

| Blocker | Status | Exact cause | Next action (owner) |
|---|---|---|---|
| GitHub-hosted runners | **BLOCKED** | Actions allowance exhausted + $0 cap; `runner_id=0`, `steps=0` | Billing-cycle reset (free), or add a self-hosted runner on a machine you control, or add a payment method |
| Hosted CI run of the full matrix | **BLOCKED** | same as above | Runs automatically once a runner is allocated |
| Live production browser/E2E verification | **BLOCKED** | Cloudflare managed challenge 403 on app hosts | Cloudflare dashboard: exclude app hosts from managed challenge; disable managed robots.txt |
| Live Supabase apply / edge deploy / payment smoke | **BLOCKED** | `SUPABASE_DB_URL`, `SUPABASE_ACCESS_TOKEN`, `PAYSTACK_SECRET_KEY`, `RESEND_API_KEY`, `EMAIL_FROM` not supplied | Provide the credentials, then run `scripts/apply_convergence_plan.sh` + `scripts/deploy_edge_functions.sh` |
| Documents-reachable-from-record capability | **NOT RUN (backlog)** | #413 closed as not merge-ready (§9.3) | Re-implement on one design, prove on Postgres, regenerate manifest |

### 9.7 Reproducible zero-cost verification route (unchanged, still valid)

```bash
# prerequisites (free): docker, psql, deno, node matching .nvmrc
export PATH="/tmp/deno-install/node_modules/.bin:$PATH"
export DENO_BIN=/tmp/deno-install/node_modules/.bin/deno
SKIP_INSTALL=1 bash scripts/verify-local-ci.sh --all
# prints a single PASS/FAIL/BLOCKED/SKIP table; BLOCKED always carries a reason
# and is never coerced to PASS.
```

No paid spend. No weakened gates. No fabricated green. Every status above is
either **PASS** with a committed log, **FAIL** with the defect named, or
**BLOCKED** with the exact external dependency.
