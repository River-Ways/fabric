# Pre-Ads Clearance — Integration Evidence (2026-10-13)

Branch: `integrate/pre-ads-clearance`
Integrated commit: `00c68936`
PR: #475

This records the executed evidence for the 16-PR pre-ads integration. It
distinguishes executed results from deferred, owner-gated work. Nothing below is
inferred.

## Zero-cost execution route

GitHub-hosted Actions runners are still not allocating (`runner_id=0`,
`steps=0` — failure before runner allocation, account-level quota). Every PR
check therefore reports UNSTABLE, which is not a code signal. The evidence
below is executed locally via `scripts/verify-local-ci.sh`, which runs the same
commands `ci.yml` runs.

## Executed result

Command: `bash scripts/verify-local-ci.sh --pre-payment` on `933185a6`.

```
RESULT: PASS — every executed gate passed.
 34 PASS · 1 SKIP · 0 FAIL · 0 BLOCKED
```

| Gate | Result |
| --- | --- |
| dependency install, typecheck, lint | PASS |
| security:all, infrastructure security | PASS |
| discovery contract (49 sitemap URLs) | PASS |
| schema drift, session lifecycle | PASS |
| design constitution, ui constitution, anti-slop, design skill stack | PASS |
| agent harness, ci burn budget, ui contract | PASS |
| localization catalog, localization format | PASS |
| governance contracts | PASS |
| edge functions (deno 2.9.7) | PASS |
| unit tests | PASS |
| production build | PASS |
| ci_shim, migrations apply | PASS |
| db:04, 08, 09, 17, 18, 19, 20, 21, 22, 23, 24 | PASS |
| ux gate (chromium + Mobile Safari) | PASS |
| db:06_payment_e2e_closeout | SKIP — deferred per mandate |

## Defects fixed (surfaced only by the combined tree)

1. `Signup.tsx` typecheck break — lucide-react 1.49.0 dropped brand icons. Added
   `src/components/GitHubMark.tsx` matching the `GoogleMark` API.
2. Inlined brand hex in `GoogleMark.tsx`, `Pricing.tsx`, `LandingCanonical.tsx` →
   routed through `--av-*` tokens (new `--av-google-*`). Design gate PASS.
3. `public/alternatives/{index,zoho,hubspot}` missing og:*/JSON-LD → added;
   `public/llms.txt` documents the `ai-citation` medium.
4. Infrastructure audit (wired by #474, never run) — removed unreferenced scratch
   file `probe.mjs`; extended the reviewed dev-reference allowance. Scan unchanged.
5. Shadowed `sso_providers` shape — migration 014's global catalog
   (`name`/`provider_type` NOT NULL) blocked 053's canonical per-business rows, so
   `get_enabled_sso_providers` always returned `[]`. New migration
   `20261013110000_reconcile_sso_providers_shadowed_shape.sql` drops the
   catalog-only NOT NULLs, adds `UNIQUE(business_id, provider)`, and proves a
   canonical row round-trips through the public lookup. Idempotent.
6. Local tooling leak — `.artifacts/` (deno toolchain + per-run logs) reached
   branch history (92MB binary). Removed from history; `.artifacts/` gitignored.

## Environment prerequisites restored locally

- `postgresql-client` 17 (apt) for the DB gates.
- `unzip` (deno installer requirement).
- `npx playwright install-deps webkit` — 33 Mobile-Safari-only failures were a
  missing-system-library prerequisite, not a code defect.
- deno 2.9.7 into `.artifacts/deno/bin` (survives `npm ci`, which prunes the
  npm-distributed deno).

## Deferred (owner-gated, not attempted)

- Real payment verification (checklist section L) — stays last per the mandate.
  Needs the approved controlled transaction and the live environment.
- Live production migration apply — needs `SUPABASE_DB_URL` and owner approval.
- Edge-function deploy + provider secrets (`PAYSTACK_SECRET_KEY`,
  `RESEND_API_KEY` + `EMAIL_FROM`, `RESEND_WEBHOOK_SECRET`, `APP_URL`).
- Cloudflare production promotion — owner-authorised, `workflow_dispatch`.

## Continuation (2026-10-13): column-level production verification

The object-level contract check proves a table exists, but not that the columns
the frontend reads exist. `scripts/verify_production_columns.py` now probes the
frontend's selected/filtered columns against live PostgREST and classifies each
confirmed absence as `DEPLOYMENT_DRIFT` (a migration defines it) or
`SCHEMA_DEFECT` (no migration ever does). It is wired into
`scripts/verify-production.sh` as the `Database columns` check.

Executed `APP_URL=https://avenize.com bash scripts/verify-production.sh`:
**43 passed, 2 failed, 0 not-confirmable.**

- Failing 1 — `comment_attachments` missing (`PGRST205`); defined in
  `20261008103000`, dependencies present.
- Failing 2 — 22 columns drifted. 16 `DEPLOYMENT_DRIFT` (apply the chain),
  6 `SCHEMA_DEFECT`.

The 6 `SCHEMA_DEFECT` references were real broken code and are now **fixed and
re-verified to 0** (see
`docs/operations/PRODUCTION_SCHEMA_DRIFT_2026-10-13.md`):

- `CompanyHome` — `approvals.data` → `approvals.amount` (pending approvals never
  reached the home page).
- `SelfAudit` — `invoices.contact_id` → `invoices.client_name` (audit silently
  reported no invoice findings).
- `subsidiaryCRM` — `crm_pipeline_stages.stage_key/is_closed/is_won` →
  `key/stage_type`.
- `marketIntelligenceQuery` — `market_intelligence_signals.subsidiary_id` →
  `business_id`.

Locked by `tests/frontend/lib/schemaDefectColumns.test.ts`. Local gate after the
fix: **all PASS, unit 1281/1281.**

### Live P0 verification (no owner credentials required)

| Check | Result |
| --- | --- |
| Auth (GoTrue v2.197.0, keyed health) | PASS |
| Google OAuth authorize (PKCE `state`) | 302 → accounts.google.com |
| App routes `/login` `/upgrade` `/auth/callback` `/signup` | 200 |
| `get_enabled_sso_providers('unknown-slug')` | `[]` (fail-safe, no error) |
| `sso_providers.provider/label/enabled` on live | `42703` — canonical columns absent |
| Real nested SEO routes (pricing/features/alternatives/answers/compare) | 200 with intended titles |
| Cloudflare authoritative (real CSP + HSTS, `server: cloudflare`) | PASS |

The SSO defect is confirmed at the column level: the deployed
`get_enabled_sso_providers` reads `sso_providers.provider/label/enabled`, which
do not exist on production, so it returns `[]` for every tenant with a real slug.
The branch's `20261013110000_reconcile_sso_providers_shadowed_shape.sql` fixes it;
it needs the production apply.

### Still open on this branch

- The Cloudflare soft-404 fix (unknown marketing-host paths → real 404) is
  code-complete and unit-tested, but **not yet deployed**: PR #475 is unmerged
  and Cloudflare production promotion is owner-authorised. Live
  `/totally-unknown-xyz` still returns 200.

## Clearance decision

**NO-GO for paid ads, with the exact blockers named.** All source-side and
disposable-database gates pass on the integrated commit. Clearance is withheld
because the mandatory live gates — production migration apply, production
authentication/RLS matrix, and the controlled real-payment proof — remain
unexecuted and require owner-authorised production actions. This matches the
standing closeout position; it is not a regression.
