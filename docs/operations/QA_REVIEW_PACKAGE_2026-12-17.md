# Independent QA review package — 2026-12-17

Status: **prepared, NOT reviewed.** No independent reviewer has executed this
package. Do not cite it as reviewed.

## Scope — three isolated branches, nothing pushed

| Worktree | Branch | Files | Theme |
|---|---|---|---|
| `avenize-closeout` | `closeout/security-invariants-gate` | 10 | dependency advisories, storage gate, config-state recovery, generated artifacts |
| `avenize-brand` | `closeout/brand-reconciliation` | 6 | brand line reconciliation (constitution + gate + metadata) |
| `avenize-ci` | `closeout/ci-security-hygiene` | 27 | action SHA pins, curl|bash removal, secret narrowing, dependabot cooldown, URL guard, Android backup |

No production change, no push, no merge, no deployment, no migration, no
secret access.

## 1. Changed-file inventory

### avenize-closeout
```
M governance/enforcement-registry.json
M package-lock.json
M package.json
M scripts/security/audit-browser-storage.mjs
M src/lib/useDbState.tsx
M src/pages/Join.tsx
M src/pages/Onboarding.tsx
M supabase/contract/production_contract.json
M supabase/migrations/20260822160000_contract_integrity_seed.sql
M tests/frontend/lib/useDbState.test.tsx
```

### avenize-brand
```
M AVENIZE-BRAND-CONSTITUTION.md
M Avenize-Brand-Guidelines.md
M docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md
M index.html
M scripts/check_brand_constitution.py
M src/styles/avenize-brand-final.css
```

### avenize-ci
```
M .github/dependabot.yml
M .github/workflows/*.yml            (15 workflow files)
M android/app/src/main/AndroidManifest.xml
M scripts/governance/edge_inventory_probe.py
M scripts/governance/production_certification.py
M scripts/governance/retrieve_security_findings.py
M scripts/probe_rpc_presence.py
M scripts/validate_convergence_plan.py
M scripts/verify_production_columns.py
M scripts/verify_production_contract.py
A scripts/lib/safe_url.py
```

## 2. Commands and raw results

| Command | Result |
|---|---|
| `npm run test:unit` (closeout) | exit 0 — 147 files, 1379 tests |
| `npm run typecheck` (closeout) | exit 0 |
| `npm run build` (brand) | exit 0 — `built in 1.26s` |
| `npm run test:unit` (brand) | exit 0 — 147 files, 1372 tests |
| `python3 scripts/check_brand_constitution.py` (brand) | exit 0 — PASS |
| `python3 scripts/check_design_constitution.py` (brand) | exit 0 — PASS, 63 files vs baseline 125 |
| `node scripts/check-ci-burn-budget.mjs` (ci) | exit 0 — 4.1 scheduled runs/day |
| `node scripts/verify-cloudflare-production.mjs` (ci) | exit 0 — 31/31 checks |
| YAML parse of every `.github/**/*.yml` (ci) | 0 invalid |
| `py_compile` of every touched script (ci) | exit 0 |

## 3. Security scan evidence

### Semgrep (`p/security-audit`, `p/owasp-top-ten`) — same packs as CI

| | Before | After |
|---|---|---|
| Total | **79** | **6** |

Closed: 57 `github-actions-mutable-action-tag`, 10 `dynamic-urllib-use-detected`,
2 `dependabot-missing-cooldown`, 2 `gha-workflow-env-secret`,
1 `gha-curl-pipe-shell`, 1 `dangerous-subprocess-use-tainted-env-args`.

Remaining, with disposition:

| Rule | Location | Disposition |
|---|---|---|
| `run-shell-injection` ×3 | `cloudflare-production.yml:47,71,147` | **Frozen file — requires authorization** |
| `exported_activity` | `AndroidManifest.xml:12` | False positive — launcher/deep-link activity must be exported |
| `x-frame-options-misconfiguration` | `cloudflare/worker.ts:106` | False positive — value is `DENY`, consistent with CSP `frame-ancestors 'none'` |
| `js-open-redirect` | `src/main.tsx:57` | False positive — destination is a constant scheme/host/path with an `encodeURIComponent`-escaped parameter |

### MobSFscan 1.2.0 (`android/`)

| | Before | After |
|---|---|---|
| ERROR | 2 | 2 (both proven false positives) |
| WARNING | 1 | **0** |
| INFO | 6 | 6 |

The two ERRORs (`android_task_hijacking1/2`) fire only when `targetSdk < 28`/`< 29`;
`android/variables.gradle` declares `targetSdkVersion = 36`. The scanner read
`minSdkVersion = 24` because it cannot evaluate the `rootProject.ext` indirection.

### Secret scanning (earlier cycle, retained)
Gitleaks 8.30.1 over 2,815 commits / 44.5 MB — 6 findings, 0 real credentials.
TruffleHog 3.100.2 (verification disabled) — 3 unverified, 0 verified, all placeholders.

## 4. Build / artifact evidence

- Brand worktree build is an **unconfigured** artifact by construction (no `.env`):
  `dist/assets/supabase-*.js` contains `placeholder.supabase.co`, contains no
  `127.0.0.1:1`.
- Served with `vite preview` and driven by Playwright/Chromium (system binary).

| Route | Requests | `placeholder.supabase.co` | `127.0.0.1:1` | External | Final URL |
|---|---|---|---|---|---|
| `/` | 21 | 0 | 0 | 0 | `/` |
| `/login` | 22 | 0 | 0 | 0 | `/login` |
| `/app` | 23 | 0 | 0 | 0 | `/login` |
| `/app/cockpit` | 23 | 0 | 0 | 0 | `/login?redirect=%2Fapp%2Fcockpit` |

Interpretation: with no configuration present the application issues **zero**
Supabase requests, never contacts the placeholder host, and the auth gate still
redirects with the return path preserved.

## 5. Frozen-file comparison

`FROZEN files=10 aggregate=MATCH diff=MATCH` — unchanged this cycle.
`cloudflare-production.yml` is untouched by design.

## 6. Known limitations

1. **No Android build or device verification.** No JDK, Gradle or Android SDK in
   this environment (`ANDROID_HOME` unset, `gradle`/`java` absent). The manifest
   change is validated statically only (XML parse, attribute assertion, MobSF
   re-scan). Device verification is outstanding.
2. **No authenticated runtime check.** The `not-configured` banner is rendered
   only on post-auth routes, so it cannot be observed unauthenticated. It is
   covered by unit tests, not by the browser trace.
3. **No configured-environment browser run.** Credentials were not available;
   "configured behaviour intact" is asserted from the unchanged auth path plus
   the redirect evidence above, not from a signed-in session.
4. **Semgrep nosemgrep annotations** are used for one call site
   (`validate_convergence_plan.py:128`) where argv is a constant list and
   `shell=False`; the justification is inline at the annotation.
5. Independent review has **not** happened.

## 7. Production verification requirements

Before any of this is described as shipped:

1. R-01/R-02/R-03 operator evidence (see `PRODUCTION_CONFIG_EVIDENCE_PROCEDURE.md`).
2. A real sign-in against production after configuration is corrected.
3. Android build + device checks for backup/restore, login and deep links.
4. Re-run of the Semgrep job in CI on the merged commit.
