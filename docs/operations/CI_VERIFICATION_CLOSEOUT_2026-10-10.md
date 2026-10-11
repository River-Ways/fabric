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

See `docs/operations/CI_LOCAL_VERIFICATION_2026-10-10.md` for the run table.
Summary: all executable gates PASS; `edge functions` BLOCKED (deno not installed
in this environment — CI installs `denoland/setup-deno@v2`).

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

## 7. Remaining blockers (exact external dependencies)

| Blocker | Exact cause | Next action (owner) |
|---|---|---|
| Runners unallocated | Actions allowance exhausted, $0 cap | Wait for billing-cycle reset, or add a payment method, or register a self-hosted runner (Settings → Actions → Runners) |
| `deno` absent locally | not installed in this environment | CI installs deno, so this gate runs there once runners return; locally it reports BLOCKED |
| Live production end-to-end | Cloudflare managed challenge (`cf-mitigated: challenge`) returns 403 on `/`, `/app/*` | Cloudflare dashboard → WAF/Bot → exclude app hosts from the managed challenge |
| Live Supabase apply / edge deploys / payment smoke | `SUPABASE_DB_URL`, `SUPABASE_ACCESS_TOKEN`, `PAYSTACK_SECRET_KEY`, `RESEND_API_KEY` not present | Apply migrations + deploy edge functions once credentials are supplied |

None of these are repository defects, and none are closed by writing a report.
