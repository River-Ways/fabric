# Avenize closeout evidence ledger — 2026-12-02

This is the single working evidence ledger for the current closeout branch. It is not release approval. Evidence is separated into repository source, independently executed local checks, provider workflow state, author-reported results, and owner-controlled blockers.

## Repository and candidate identity

- Repository: `akinsify00511-cpu/fabric`
- Current main observed: `ee853666ec98fde08273db0f83dad35f6829b227`
- Working PR: [#852 — Cloudflare preview isolation and PR workflow hardening](https://github.com/akinsify00511-cpu/fabric/pull/852)
- Branch: `fix/cloudflare-pr-secret-isolation-20261201`
- Source head before this ledger commit: `a4f1c60d30d879c03f481c4369e5ca59e5143ae4`
- Base: `main` at `ee853666ec98fde08273db0f83dad35f6829b227`
- PR state: open, draft, mergeable; not merged.
- GitHub connector exposes commit SHA and file blob SHAs but not the commit tree object for this candidate. Tree SHA is therefore **not available from this run** and is not guessed.
- Main was not modified.

## Implemented security changes

1. `.github/workflows/cloudflare-preview.yml`
   - Pull-request workflow is build-only and receives no Cloudflare/Supabase secrets.
   - Explicit `contents: read` permission.
   - Checkout uses `persist-credentials: false`.
   - No Worker deploy/delete command in the untrusted PR workflow.

2. `.github/workflows/cloudflare-trusted-preview.yml`
   - Credentialed preview deploy/cleanup is a manual `workflow_dispatch` workflow.
   - Both jobs are restricted to `refs/heads/main` and an explicit operation input.
   - Cloudflare credentials are scoped to the deploy/delete steps.
   - Read-only repository permission and non-persisted checkout credentials.
   - This is a preview Worker path, not production deployment.

3. `.github/workflows/ci.yml`
   - Removed unused workflow-wide `SUPABASE_TEST_URL` and `SUPABASE_TEST_KEY` secret injection.
   - Repository code search found no consumer of either variable outside this workflow declaration.
   - The database job uses its disposable PostgreSQL service; no remote Supabase test credential is needed by this workflow.
   - Existing `contents: read` permission and PostgreSQL 15 health-check configuration are preserved.

4. PR-triggered verification workflows now explicitly use `permissions: contents: read` and disable checkout credential persistence for every checkout:
   - `launch-performance.yml`: 1/1 checkout.
   - `mobile-native-build.yml`: 2/2 checkouts.
   - `ux-tests.yml`: 3/3 checkouts.
   - `schema-drift.yml`: 8/8 checkouts.
   - `store-readiness.yml`: 1/1 checkout.

5. `tests/test_preview_workflow_safety.py`
   - Adds regression coverage for the unused CI secret declarations.
   - Checks that the five additional PR workflows declare read-only repository permissions and do not persist checkout credentials.
   - Corrects the credential-binding count assertion to count the complete YAML binding, not both the variable name and its secret reference separately.

The existing PR #852 changes also remove the unused Vercel CLI package from the package manifest/lockfile and update the marketing smoke contract. Cloudflare remains authoritative; Vercel remains disabled.

## Exact source read-back

GitHub file read-back on the working branch confirmed these blob SHAs and source properties:

| File | Blob SHA | Source check |
|---|---|---|
| `.github/workflows/cloudflare-preview.yml` | `3ec696d88e9952975a798f22dbd7877444a9f6f2` | read-only, secretless, checkout persistence off |
| `.github/workflows/cloudflare-trusted-preview.yml` | `018709c5a28c41046d7e3cd8da91e4d1ae645d8f` | manual/main-only, scoped credentials, 2/2 checkout persistence off |
| `.github/workflows/launch-performance.yml` | `64a43b5ee9466bf9898748d7c9d25efc7e2fa2f4` | read-only, 1/1 checkout persistence off |
| `.github/workflows/mobile-native-build.yml` | `9113cc5eccd2527ecbbc2558ae390dd9a1264416` | read-only, 2/2 checkout persistence off |
| `.github/workflows/ux-tests.yml` | `75f87358e9536c08a8f30a9a91bb80f0875bd12b` | read-only, 3/3 checkout persistence off |
| `.github/workflows/schema-drift.yml` | `9d9a91a8baa089f83016cf91c1a15258a98b681a` | read-only, 8/8 checkout persistence off |
| `.github/workflows/store-readiness.yml` | `c72374daa89b96d9b6def5182f38f82808d5b9a4` | read-only, 1/1 checkout persistence off |
| `.github/workflows/ci.yml` | `69704d60d2e5352b39e86502c3413f4949ac26af` | neither unused Supabase test variable remains |
| `tests/test_preview_workflow_safety.py` | `840cc5b74d7c11e3e570b8add5c50cea5a7f212d` | six regression tests in source |

## Local verification actually executed

Command:

```bash
python3 tests/test_preview_workflow_safety.py
```

Result: **6 tests, OK** in an isolated Python fixture.

Verification boundary:
- The exact test source was fetched from the candidate and its Git blob SHA matched `840cc5b74d7c11e3e570b8add5c50cea5a7f212d`.
- The Cloudflare PR, trusted-preview and launch-performance workflow fixtures matched their exact GitHub blob SHAs during the local run.
- The additional mobile/UX/schema-drift/store-readiness checks ran against focused fixtures; the exact current branch files were separately fetched from GitHub and checked for the expected read-only permission and checkout-persistence counts listed above.
- The exact branch `ci.yml` was fetched and confirmed not to contain either removed secret name.
- This was not a full repository checkout, npm install, TypeScript build, Playwright run, native build, or GitHub Actions execution.

## GitHub Actions evidence on the exact candidate

On source head `a4f1c60d30d879c03f481c4369e5ca59e5143ae4`, the connector reported 18 PR-triggered workflow runs.

Representative runs:
- CI: [46889043024](https://github.com/akinsify00511-cpu/fabric/actions/runs/46889043024)
- Cloudflare PR build: [46889042814](https://github.com/akinsify00511-cpu/fabric/actions/runs/46889042814)
- Launch performance: [46889042866](https://github.com/akinsify00511-cpu/fabric/actions/runs/46889042866)
- Store readiness: [46889043126](https://github.com/akinsify00511-cpu/fabric/actions/runs/46889043126)

The following sampled job step arrays were empty:
- CI Type Check job `143487831646`
- Cloudflare PR build job `143487829457`
- Launch performance job `143487827837`
- Store readiness job `143487831042`

Therefore those failures occurred before any step executed. They are **not** evidence that the new tests/builds failed. The mobile native run `46889042922` was still queued at the last read. No GitHub Actions test/build pass is claimed.

## Migration rehearsal classification correction

PR [#834](https://github.com/akinsify00511-cpu/fabric/pull/834) reports a PostgreSQL 15 fresh apply of 469/469 migrations and a 93/469 raw replay failure against an already-migrated database.

A review comment was added (comment ID `7346575958`) to distinguish raw SQL re-execution from the actual migration-runner contract:
- `scripts/check_migration_apply.py` explicitly refuses a non-empty database via `assert_fresh_database()`.
- It applies each migration once to a fresh database.
- The 93 duplicate relation/policy/type/trigger/function errors demonstrate that blind raw SQL re-execution is not universally idempotent; they do not by themselves prove a versioned migration runner re-applies recorded versions.
- Do not edit historical migrations solely to satisfy blind raw re-execution without first testing the actual versioned migration runner twice against the same disposable database.
- The `business_branding` shadowed-column defect was separately reproduced and the existing repair migration supplied the 20 missing columns.

The convergence validator/guard wiring is present in open draft PR #827, head `8bec0e321cbb4e0ed6f2387c58c41ad5d6ec956b`; it is not on main. Comparison against current main `ee853666ec98fde08273db0f83dad35f6829b227` is diverged, 29 commits ahead / 2 behind. It needs independent review and careful reconciliation before main is covered.

The approved convergence snapshot still lacks fresh, owner-authorized source reports and uses a placeholder target. That remains a genuine blocker.

## Avenize X / closeout status

Not certified complete:
- No measured p50/p95 startup, route, interaction, freshness or recovery baseline, and no before/after performance result.
- No independently verified faster navigation/loading.
- No browser-measured adaptive rendering prototype and low-end fallback.
- No safe offline draft/queue/conflict/reconnect proof.
- No authorized AI business-summary execution.
- No genuine generated UniFFI Kotlin/Swift bindings and native tests.
- Desktop foundation/workspace and design-token reconciliation remains open.
- No exact-head browser/accessibility certification for the current integrated web candidate.
- Cross-platform auth, permissions, CRM, projects, finance, HR, sync, upgrades and rollback are not certified.
- Ads Gate remains NO-GO. Payment verification remains last and requires explicit owner authorization.

## Runtime and safety boundary

- No six-agent pool or durable dispatcher was available/confirmed in this run. OpenHands Automation A/B/C evidence is task-level sandbox execution, not proof of six-way concurrency or durable handoff.
- TinyFish remains wallet-blocked; no top-up or paid spend.
- No self-hosted runner, user device, paid infrastructure, billing change, or secret request.
- No merge, production deployment, production write, migration, migration-manifest change, live payment, or release certification.
- Owner-controlled remaining items include runner availability, owner-authorized read-only database probe and report reapproval, independent human review, Cloudflare account assurance and final release authorization. Apple/Google enrolment, identity/legal/payment acceptance, signing credentials and store submission remain later owner-only handoff items.


## Financial settlement hardening — PR #725

A separate high-risk payment workstream was advanced without initiating any payment or production operation.

- PR: [#725 — invoice authorization and atomic Paystack settlement](https://github.com/akinsify00511-cpu/fabric/pull/725)
- Branch: `fix/p0-financial-authorization-settlement-2026-11-13`
- Base: `ac47415d0a2173cb35f27fc6c0da735d28c5ee85`
- Current main observed: `ee853666ec98fde08273db0f83dad35f6829b227`
- Candidate head after the fix: `70466f14dd9f97d3d99d3770948eaf6920d5798f`
- PR state: open, draft, mergeable; compare against current main is diverged, 41 ahead / 11 behind. No merge.
- Migration blob: `3b1ac47027b0ac5e04fec56b2c050586088cec3d`
- SQL regression blob: `23723345be03931828a5e23db9adf86d174d9cb5`
- Implementation commits: `5e51e592c1b9d5e20d77bbc60cb6dcd11ace39d4`, `eac379164f6555fd043f583e04555c905ef2346d`, `70466f14dd9f97d3d99d3770948eaf6920d5798f`.

### Defect corrected

The completed-settlement branch previously returned `idempotent: true` before checking the retry's requested amount and currency. It did not mutate the completed ledger, but it could acknowledge a mismatched retry as successful.

The branch now requires a consistent `success/completed` row and revalidates requested amount, provider gross amount, and null-safe trimmed case-insensitive currency before returning idempotent success. Mismatches return `AMOUNT_OR_CURRENCY_MISMATCH` without downgrading or mutating a completed settlement. The pending-settlement comparison uses the same null-safe currency normalization.

The rollback-only SQL regression now checks mismatched amount, mismatched currency, a valid normalized currency retry, and preservation of the completed ledger state.

### Verification boundary

- Exact-source static contract checks: **8/8**.
- Exact-head GitHub runs sampled: CI `46890693459`, chain verification `46890693487`, schema drift `46890693210`, Cloudflare preview `46890693423`, mobile native `46890693670`.
- Sampled migration-apply, fresh-chain, schema-drift, Cloudflare preview, Android and iOS job step arrays were empty. No PostgreSQL or native build step executed.
- No PostgreSQL 15/17 execution of `tests/database/52_paystack_atomic_settlement.sql` is claimed.
- No Paystack API request, live payment, production database write, migration or deployment occurred.
- PR #725 requires independent review and reconciliation against current main before any merge.
