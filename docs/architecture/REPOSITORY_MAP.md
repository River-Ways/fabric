# AVENIZE REPOSITORY MAP

**Purpose:** the entry point for any agent or engineer working in this repository.
Read this before touching code. It exists so the architecture does not have to be
re-derived from 436 source files on every session.

**Verified against:** `origin/main` @ `ee85366` (2026-12-02).
**Method:** direct tree inspection + `npx tsc -b --noEmit` (exit 0) after `npm ci`.
Anything below is a path you can open, not a claim about intent.

Companion documents:
- `docs/architecture/DUPLICATION_INVENTORY.md` — what already exists twice (read before building anything new).
- `docs/architecture/FILE_OWNERSHIP_AND_BLAST_RADIUS.md` — which files collide across the 40 open PRs.
- `docs/architecture/AVENIZE_MASTER_PRODUCT_ARCHITECTURE.md` — system shape and invariants.
- `docs/architecture/SUBSYSTEM_INVENTORY.md` — capability completeness per subsystem.

---

## 1. Shape in one screen

| Layer | Technology | Lives in | Notes |
|---|---|---|---|
| Client SPA | Vite + React 19 + TypeScript, Tailwind v4 | `src/` | 157 pages, 92 components, 167 lib modules |
| API surface | Supabase PostgREST (tables + RPCs) | `supabase/migrations/` | 469 migrations; RLS is the authorization boundary |
| Server logic | Supabase Edge Functions (Deno) | `supabase/functions/` | 37 functions + `_shared/` |
| Edge/proxy | Cloudflare Worker | `cloudflare/worker.ts`, `wrangler.jsonc` | **Authoritative production runtime** |
| Build/deploy | npm scripts + GitHub Actions | `package.json`, `.github/workflows/` | 39 workflows, 90 scripts in `scripts/` |
| Mobile | Capacitor shell around the web build | `capacitor.config.ts`, `android/`, `ios/` | The Expo app was retired; do not reintroduce `mobile/` |

There is **no separate backend service**. The SPA talks to Postgres directly. If
you are reasoning about authorization, RLS and the `SECURITY DEFINER` RPC guards
are the boundary — not `src/lib/permissions.ts`, which is UX gating only.

---

## 2. Where to change what

| Task | Go here | Do not go here |
|---|---|---|
| Business logic / data calls | `src/lib/<domain>.ts`, `src/lib/businessOS.ts` | inline `supabase.from(...)` in a page |
| A page or screen | `src/pages/<Name>.tsx` | a new page file for an existing route |
| Shared UI primitive | `src/components/` | a page-local copy |
| Route registration | `src/App.tsx` | ad-hoc `<Link>` targets with no route |
| Schema change | new file in `supabase/migrations/` | editing an applied migration |
| RPC / tenant guard | the migration that defines it + the `zz*` closure files | a new parallel RPC with the same purpose |
| Edge function | `supabase/functions/<name>/index.ts` | a second function for the same job |
| Design token | `src/styles/avenize-brand.css` (see §5 — currently contested) | a hex literal in a component |
| Test | `tests/frontend/`, `tests/database/`, `tests/ux/` | a throwaway script |

---

## 3. The "one of each thing" table

Each concern below has **one intended owner**. Where reality diverges, the
divergence is recorded in `DUPLICATION_INVENTORY.md` — read that before you add
a sixth option.

| Concern | Authoritative implementation | Status |
|---|---|---|
| Supabase client | `src/lib/supabase.ts` (single export) | clean |
| Auth session + membership | `src/lib/AuthContext.tsx` (`MembershipState`, `deriveMembership`) | clean, single provider |
| Route guard | `src/App.tsx` (`RequireAuth`, `OnboardingGate`, `MfaGate`) + `src/components/RequireModule.tsx` | clean |
| Tenant guard (DB) | `public.get_current_staff()` + `zz*_tenant_rpc_authorization_closure.sql` | clean in shape, see inventory for exceptions |
| Permission matrix (UX) | `src/lib/permissions.ts` **and** `AuthContext.ROLE_PERMISSIONS` | **duplicated** |
| Module gate | `src/lib/useModuleAccess.ts` → `can_access_module()` (two flags: entitled × ready) | authoritative |
| Entitlements / plans | `src/lib/useSubscriptionData.ts` (DB-driven) | **4 competing implementations**, see inventory |
| Money formatting | `src/lib/format.ts` (`formatCurrency`, `formatCompactCurrency`) | **duplicated 3×** |
| Money arithmetic | *(none — computed inline per page in JS floats)* | **missing**, see inventory |
| Design tokens | `src/styles/avenize-brand.css` | **5 competing `--av-primary` definitions** |
| Appearance (user) | *(none)* | **missing** — `BrandingContext` is business-level |
| Email send | `supabase/functions/email-service/index.ts` + `_shared/emailRender.ts` | **1 bypassing duplicate** |
| Payments | `payment_transactions` ledger + `paystack-*` functions | **dual provider** (Paystack + Paddle) |
| AI answer path | `supabase/functions/ask-avenize/` + `src/lib/copilotRouter.ts` | authoritative |
| AI act path | `sarah-*` functions (8) + `src/lib/sarahOrchestrator.ts` | authoritative but large |
| Event bus | `business_events` + `emit_business_event` + handlers | clean |
| Analytics events | `record_analytics_event` RPC (`src/lib/eventTracker.ts`) | clean |
| Error capture | `src/lib/errorCapture.ts` → `platform_error_events`; Sentry optional | clean |
| Notifications | `notifications` table + `NotificationBell` | clean |

---

## 4. Money

**Formatting** (display only):
- `src/lib/format.ts` → `formatCurrency`, `formatCompactCurrency`, `formatNumber`.
- `src/lib/localization.ts` → `formatLocalizedCurrency` (locale-aware).
- `src/lib/businessOS.ts:1317` → `formatNaira` (legacy alias).
- `src/pages/OperationalIntelligenceDesks.tsx:80` → a private `formatMoney`.

**Arithmetic:** there is no money module. Totals are computed inline in pages,
in JavaScript floating point, e.g.:

```
src/pages/FinanceCenter.tsx:94   reduce((sum, d) => sum + (d.outstanding_amount || 0), 0)
src/pages/CashFlow.tsx:53        reduce((sum, e) => sum + (e.amount || 0), 0)
src/pages/Payments.tsx:20        reduce((s, p) => s + Number(p.amount), 0)
```

**The payment ledger already uses integer minor units** (`payment_transactions.amount_cents`).
Business finance tables do not. Do not assume one unit; check the column name
(`*_cents` = minor units, bare `amount` = major units as a numeric).

If you add financial arithmetic, do not add a fourth helper. The intended end
state is one module exporting integer-minor-unit helpers, with formatting kept
separate (see directive control B2).

---

## 5. Design tokens and appearance

**Load order** (`src/main.tsx` → `src/styles/avenize.css` → `../index.css` →
`avenize-brand.css` → `avenize-design-constitution.css`):

```
src/styles/avenize.css
  ├── ../index.css                     (tailwind + avenize-brand.css)
  │     └── avenize-brand.css          (--av-primary: var(--av-brand-navy))
  │           └── avenize-design-constitution.css   (--av-primary: #155bb4)
  ├── app-brand-overrides.css          (--av-primary: #111111)
  ├── avenize-brand-final.css          (--av-primary: #111111, twice)
  ├── avenize-visual-system.css
  ├── accessibility-overrides.css
  ├── avenize-final-experience.css
  ├── avenize-homepage-excellence.css
  ├── avenize-design-refinement.css
  └── avenize-marketing-site-refinement.css
```

**`--av-primary` is declared five times with three different values.** The
cascade winner today is `#111111`, and then `BrandingContext` overwrites it at
runtime with `rgb(6, 74, 143)` on every page load. See the inventory.

**Appearance is not user-scoped.** `src/lib/BrandingContext.tsx` reads and writes
`business_branding` (one row per **business**) and pushes `primary_color`,
`theme_mode`, `border_radius` onto the global CSS custom properties on
`document.documentElement`. A user therefore cannot have a personal theme, and
one admin's branding choice changes every colleague's screen.

---

## 6. Auth and tenant isolation

- Provider: `src/lib/AuthContext.tsx` — the only `AuthProvider`. Do not add a second.
- Membership states: `loading | anonymous | member | onboarding_required | deactivated | error`.
- Business creation: `create_business_and_owner` (see `zzz_auth_protocol_repair.sql`).
- Tenant scoping in SQL: `business_id IN (SELECT business_id FROM public.get_current_staff())`.
- Cross-tenant test suites: `tests/database/04_rls_attack_suite.sql`, `07`, `08`, `27`–`29`.
- `SECURITY DEFINER` + `business_id` parameter **must** carry a membership guard.
  The `998_create_all_missing_tables.sql` blanket `GRANT EXECUTE ... TO authenticated`
  runs late, so a `REVOKE` only holds if it is re-asserted in a `zz*` file.

---

## 7. Email

- Canonical: `supabase/functions/email-service/index.ts`, rendering via
  `supabase/functions/_shared/emailRender.ts`, templates in
  `transactional_email_templates`, delivery ledger in `email_events`.
- Queue: `queue_email` RPC; drained by the `email-service` `process` action.
- Provider: Resend (`RESEND_API_KEY`, `EMAIL_FROM`).
- **One bypass exists:** `portal-invitation-send/index.ts` calls
  `api.resend.com` directly and hand-rolls HTML. Do not add a third.

---

## 8. AI

Two paths, deliberately different, both real:

1. **Answer** — `src/pages/AskAvenize.tsx` → `ask-avenize` edge function.
   Deterministic router (`src/lib/copilotRouter.ts`) answers from governed data
   first; an LLM is an optional fallback; an honest no-data answer is the last
   resort. The edge function mirrors the router — Deno cannot import `src/`.
2. **Act** — `sarah-plan` → `sarah-approval` → `sarah-execute`
   (+ `sarah-decision`, `sarah-delegate`, `sarah-adjudicate`, `sarah-specialist-run`),
   driven by `src/lib/sarahOrchestrator.ts`, gated by
   `src/lib/sarahConstitution.ts` / `sarahActionIntent.ts`.

Deterministic intelligence itself is SQL, not an LLM: `business_brain`,
`diagnose_business`, `next_best_action`, `business_value_ledger`.

---

## 9. Database conventions

- One migration per change, `supabase/migrations/<timestamp>_<name>.sql`.
- **Never edit an applied migration.** Add a new one.
- Ordering matters: `zz*`-prefixed files sort last and are where closures live.
- Every migration must be re-runnable. `CREATE TABLE IF NOT EXISTS` is a silent
  no-op when an earlier migration created the table with a different shape —
  that class has caused repeated production drift. Reconcile additively with
  `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` in a later file.
- RLS on every business-scoped table; no policy that reads another RLS-protected
  table directly (that recurses — use a `SECURITY DEFINER` predicate instead).
- Verify with `scripts/check_migration_apply.py` against a genuinely empty
  database (it refuses one that already has `businesses`/`staff`).

---

## 10. Toolchain

| Item | State |
|---|---|
| Node version pin | `.nvmrc` = `24.18.0`; every CI job uses `node-version-file: '.nvmrc'` |
| Engine declaration | `package.json` `engines`: `node >=24 <25`, `npm >=10` (advisory — no `engine-strict`) |
| Package manager | npm, **not** pinned by `packageManager` — corepack is not used anywhere, and declaring an exact npm version that CI does not resolve would be a false claim |
| Lockfile | `package-lock.json` committed; CI installs with `npm ci` (fails on drift); `scripts/verify-dependency-integrity.mjs` runs as the first `build` step |
| Python | `python3` + stdlib only for gates; no `uv`/`requirements.txt` — do not introduce one |
| Playwright browsers | **not provisioned by the repo.** Fresh machines need `npx playwright install-deps webkit && npx playwright install chromium webkit`. An incomplete webkit tree installs "successfully" and then fails at run time |
| Native deps | `postgresql-client` (for `psql` in the DB gates) and a Docker daemon (for the `db:*` suites). Neither is declared anywhere — this is the largest remaining environment gap |
| Devcontainer / mise | none |

Known environment failure modes, so you do not re-diagnose them:
- No `node_modules` → `npx tsc` may fetch the wrong `tsc` package and hang. Run `npm ci` first.
- Docker not running → `verify-local-ci.sh --with-db` silently skips every `db:*` gate and still prints PASS. Start the daemon and confirm the container exists before trusting a green DB result.
- `npx vitest run` ≠ `npm run test:unit` (see below).

---

## 11. Authoritative commands

Run these; do not invent substitutes.

| Purpose | Command |
|---|---|
| Type check | `npx tsc -b --noEmit` |
| Unit tests | `npm run test:unit` |
| Lint | `npm run lint` |
| Production build | `npm run build` |
| Full local CI (the CI-equivalent gate) | `bash scripts/verify-local-ci.sh --all` |
| Contract manifest determinism | `python3 scripts/generate_contract_manifest.py` (must produce no diff) |
| Design constitution | `npm run avenize:ui:constitution` |
| Brand constitution | `npm run avenize:brand:check` |
| Pricing constitution | `python3 scripts/check_pricing_constitution.py` |
| Governance verdict | `npm run avenize:governance` |
| Schema drift | `npm run avenize:governance:schema` |
| Migration rehearsal | `python3 scripts/check_migration_apply.py` (empty DB) |
| Live contract probe | `APP_URL=https://app.avenize.com bash scripts/verify-production.sh` |

`npx vitest run` is **not** equivalent to `npm run test:unit` — it also
discovers `tests/security/**`, which can block a release verdict on a suite the
CI job does not run.

---

## 12. Protected files and prohibited operations

**Do not modify without the integration lead:**
- `src/lib/AuthContext.tsx`, `src/lib/supabase.ts`, `src/App.tsx` route guards
- `src/styles/avenize-brand.css` and any file declaring `--av-*` tokens
- `wrangler.jsonc`, `cloudflare/worker.ts`, `vercel.json`
- `supabase/migrations/*` that are already applied to production
- `.github/workflows/ci.yml` and the other required-status workflows
- `package.json` / `package-lock.json` (dependency changes)

**Never:**
- Push to `main` directly.
- Apply migrations to production, deploy, or change payment configuration without
  explicit authorization.
- Weaken a security control, RLS policy, or test to make a gate pass.
- Add a second implementation of anything in §3. If the existing one is wrong,
  fix it in place.
- Commit generated artifacts without regenerating them (`production_contract.json`,
  `contract_integrity_seed.sql`, manifests) — the determinism gate diffs against git.

---

## 13. Starting a task

1. Read this file, then `DUPLICATION_INVENTORY.md`.
2. `git log --oneline -5` and `git status` — confirm the actual baseline.
3. Find the authoritative owner in §3. If it is marked duplicated or missing,
   say so before building.
4. Make the smallest change that fixes the confirmed defect.
5. Verify with §11. Report the command output, not a summary of it.
