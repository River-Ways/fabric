# FILE OWNERSHIP AND BLAST RADIUS

**Directive control A5.** Produced before any parallel implementation, because the
measured state makes parallel implementation unsafe as currently practised.

**Measured:** 2026-12-02, against `origin/main` @ `ee85366`, via the GitHub API
(`pulls?state=open` + per-PR file lists). Every number below is a count from that
call, not an estimate.

---

## 1. The finding that changes the plan

| Metric | Value |
|---|---|
| Open pull requests | **100** |
| Open non-Dependabot pull requests | **97** |
| Of those, drafts | **96** |
| Of those, ready for review | **1** |
| Oldest open PR | 2026-11-13 (19 days) |
| Newest open PR | 2026-12-01 |
| Distinct files touched across all open PRs | **926** |
| Files touched by more than one open PR | **280** |
| PRs touching `.github/workflows/` | 51 |
| PRs touching `supabase/migrations/` | 33 |
| PRs touching brand / theme / tokens | 17 |
| PRs touching payments / billing | 12 |
| PRs touching consent / analytics | 11 |

Parallel implementation is not a risk to be managed — **it has already happened,
uncontrolled, and almost nothing has landed.** 96 of 97 candidate branches are
drafts, the oldest is 19 days old, and 926 files are in flight simultaneously.
Adding P0–P8 streams on top of this would produce a tenth generation of
near-duplicate branches, not a release.

The binding constraint is therefore not agent throughput. It is **merge capacity**.

---

## 2. Highest-collision files (the blast radius)

A file listed here cannot be safely changed by two streams at once. Counts are
the number of open PRs modifying that file.

| File | PRs | Why it collides |
|---|---|---|
| `.github/workflows/ci.yml` | **31** | Every stream wants a gate |
| `package.json` | **22** | Every stream adds a script or dependency |
| `src/App.tsx` | **14** | Every stream adds a route |
| `.artifacts/migration-rehearsal.json` | 13 | Generated evidence, re-committed per run |
| `.github/workflows/cloudflare-preview.yml` | 13 | Deploy path |
| `scripts/check_brand_constitution.py` | 13 | Brand gate |
| `scripts/verify-local-ci.sh` | 13 | Local gate runner |
| `.github/workflows/schema-drift.yml` | 12 | DB gate |
| `wrangler.jsonc` | 12 | Production runtime config |
| `index.html` | 11 | Meta / consent / boot |
| **`src/lib/BrandingContext.tsx`** | **11** | The single appearance/branding authority |
| `package-lock.json` | 10 | Dependency resolution |
| `scripts/verify-cloudflare-production.mjs` | 9 | Release gate |
| `src/components/Shell.tsx` | 9 | Navigation |
| `src/components/CookieConsent.tsx` | 8 | Consent |
| `src/pages/Dashboard.tsx` | 8 | Landing surface for every "insight" feature |
| `cloudflare/worker.ts` | 7 | Production runtime |
| `src/pages/LandingCanonical.tsx` | 7 | AG-01 lives here |
| `src/lib/businessOS.ts` | 6 | The 3,376-line god module |

**The single most contended file is `src/lib/BrandingContext.tsx` (11 PRs).** It is
also the file that must change to build user-scoped appearance (see
`DUPLICATION_INVENTORY.md` §2). Any appearance work started before this backlog is
cleared will be rewritten.

---

## 3. Confirmed pairwise collisions on the brand/appearance path

Five open PRs all claim the same outcome. They do not agree on mechanism.

| PR | Branch | Files | Mechanism |
|---|---|---|---|
| #842 | `work/ads-gate-experience-acceleration` | 60 | Obsidian + Electric Lime; touches `BrandingContext`, `worker.ts`, 6 workflows, `index.html`, `Signup`, `Login`, `CRM` |
| #845 | `fix/ads-consent-brand-token-mainline` | 7 | Align tokens + gate Cloudflare; touches `BrandingContext`, `app-brand-overrides.css`, `avenize-brand-final.css`, `CookieConsent` |
| #840 | `closeout/ads-gate-brand-enforcement-fast` | 8 | Enforce brand/UI constitutions; touches `LandingCanonical.tsx`, gates |
| #810 | `feat/brand-aware-editorial-system` | 6 | Swiss-editorial; touches `BrandingContext`, `BrandingSettings`, `Dashboard`, new `avenize-editorial-system.css` |
| #854 | `fix/closeout-brand-and-attendance-feedback` | 5 | Brand + attendance feedback; touches `index.html`, `package.json`, `wrangler.jsonc` |

Direct overlaps:
- `BrandingContext.tsx`: **#842, #845, #810**
- `src/styles/avenize-brand-final.css` and `app-brand-overrides.css`: **#845** (the files that declare `#111111`)
- `CookieConsent.tsx`: **#845, #849, #847**
- `cloudflare/worker.ts`: **#842, #847**
- `LandingCanonical.tsx`: **#840, #846**
- `tests/frontend/lib/deployContract.test.ts`: **#851, #852, #854**

Merging any one of these makes the others conflict. Deciding between them is a
product decision (which visual language ships), not an engineering one, and it must
be made **once**, before appearance work starts.

---

## 4. Stream ownership

One owner per stream. An owner may not modify another stream's files without the
integration lead reassigning them in writing.

| Stream | Owns | May not touch |
|---|---|---|
| **A. Integration lead** | `AGENTS.md`, `docs/architecture/*`, `docs/operations/*`, merge order, PR triage | any source file |
| **B. Release / Ads Gate** | `src/pages/LandingCanonical.tsx`, `src/components/CookieConsent.tsx`, `public/marketing/**`, `scripts/ads-readiness-gate.mjs` | design tokens, `BrandingContext` |
| **C. Brand foundation** | `src/styles/avenize-brand.css`, token declarations, `AVENIZE-BRAND-CONSTITUTION.md` | `BrandingContext`, page files |
| **D. Appearance** | a **new** `src/lib/AppearanceContext.tsx` + its provider/persistence; `BrandingContext` only to *remove* its global token writes | `avenize-brand.css` token values, page files |
| **E. Database / reliability** | `supabase/migrations/**`, `scripts/check_migration_apply.py`, `governance/ordered_migrations.json` | client source |
| **F. QA / certification** | `tests/**`, `scripts/verify-local-ci.sh`, evidence artifacts | implementation files |
| **G. CI / platform** | `.github/workflows/**`, `wrangler.jsonc`, `cloudflare/worker.ts` | product source |
| **H. Product (FounderOS)** | new `src/pages/**` for its own routes, `src/lib/founderos*.ts` | billing, auth, tenant model, `App.tsx` route block (request a slot) |

Shared files requiring a written handoff before edit: `src/App.tsx`,
`package.json`, `src/lib/businessOS.ts`, `src/components/Shell.tsx`, `index.html`.

---

## 5. Sequencing (non-negotiable)

1. **Triage the 97 open PRs.** For each: superseded / close / land. Until the
   count is small, every new branch multiplies conflicts. (See §6.)
2. **Land the token decision** (stream C): one file declares `--av-primary`, one
   value. Nothing else can proceed safely until this is settled.
3. **Then** build user appearance (stream D) against a stable token base.
4. **In parallel only where ownership is disjoint:** Ads Gate fixes (B) do not
   touch tokens or `BrandingContext`, so B may run alongside C.
5. **Module adoption last**, in batches, after the provider exists.

The appearance rollout is explicitly *not* a global migration gate. Landing-page
and journey fixes proceed independently — but only because they own different
files, not because they are urgent.

---

## 6. PR triage protocol

For each of the 97:

1. **Read the diff, not the title.** Titles overlap heavily
   (`ads-gate`, `closeout`, `brand`) and describe intent, not content.
2. Classify:
   - **SUPERSEDED** — its change already exists on `main`, or a newer branch
     contains it. Close with a one-line reason and a link.
   - **LAND** — small, single-purpose, tests pass on its own head. Rebase, verify,
     merge. Prefer the smallest diff that achieves the outcome.
   - **HARVEST** — contains one good change buried in a large branch. Extract that
     change to a fresh branch off `main`; close the original.
   - **HOLD** — genuinely blocked on a decision (e.g. which brand language ships).
     Record the decision needed and who makes it.
3. Never merge a draft to unblock a number. A draft is an unfinished proposal.
4. Generated artifacts (`.artifacts/*`, `production_contract.json`,
   `contract_integrity_seed.sql`, manifests) are **regenerated, never merged**.
   Thirteen PRs each commit `.artifacts/migration-rehearsal.json`; those will
   conflict on every rebase and none of them carry information the others lack.

**Exit criterion for this phase:** fewer than 10 open non-Dependabot PRs, each
single-purpose and mergeable, before any new stream opens a branch.

---

## 7. Why this is written down

The directive asks agents to work in parallel "only where ownership permits". That
permission cannot be inferred from a directory listing — it has to be measured.
The measurement says it does not currently permit it. Recording that here stops the
next session from re-deriving it, and stops a well-intentioned agent from opening
branch number 98.
