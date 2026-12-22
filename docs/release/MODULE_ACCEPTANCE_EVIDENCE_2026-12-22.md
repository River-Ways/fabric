# Cross-Platform Acceptance Evidence — 2026-12-22

Covers the mission's acceptance responsibilities: mobile and desktop browser
acceptance, the Rust/GPUI desktop assessment, Windows acceptance, and the
accessibility / keyboard / performance baseline.

Every result below was produced in this environment. Commands are given so a
validator can reproduce them; nothing is asserted from another session's run
log.

---

## 1. Desktop and mobile browser acceptance

`npx playwright test tests/ux --project=chromium --project="Mobile Safari"`

| Project | Engine | Viewport | Result |
| --- | --- | --- | --- |
| `chromium` | Desktop Chrome | 1280×720 | pass |
| `Mobile Safari` | WebKit (iPhone 12) | 390×844 | pass |
| **Total** | | | **84 passed (1.7m), exit 0** |

Suites exercised: accessibility, keyboard navigation, error states, tap-target
size and spacing, empty states, navigation, module gate, visual regression,
responsive overflow, production auth funnel, acquisition telemetry.

This is the same gate `ci.yml` runs, executed here against a local dev server.

### What this does *not* prove

The run has no Supabase credentials (`VITE_SUPABASE_URL` is unset in this
environment), so authenticated journeys were skipped by the suites' own
session gate rather than exercised. The cross-module **behaviour** is therefore
evidenced by the database journey suite
(`tests/database/45_module_integration_acceptance.sql`, 13 journeys against a
real PostgreSQL chain), not by a browser click-path. A browser-level
cross-module test requires a seeded account and is listed as residual work in
`CUSTOMER_ONE_INDEPENDENT_ASSESSMENT.md`.

---

## 2. Rust / GPUI desktop application assessment

**Finding: there is no Rust or GPUI component in this repository, and none is
required by the current release.**

Evidence:

| Probe | Result |
| --- | --- |
| `find . -name "*.rs" -not -path "./node_modules/*"` | no files |
| `find . -name "Cargo.toml"` | none |
| `grep -i "gpui" package.json` / repo-wide | no references |
| `npx cap ls` | `@capacitor/android`, `@capacitor/ios` only — no `electron`, `tauri`, or Windows platform |
| `package.json` dependencies | `@capacitor/{android,ios,app,core,cli}` — mobile shells only |

The desktop story is the web application itself. That is a deliberate
architecture (the SPA + Cloudflare Worker is the single product surface; the
Capacitor shells wrap the same build), not an unfinished port. A GPUI shell
would be a second UI implementation of the entire product with no functional
capability the web build lacks.

Consequence for acceptance: there is no native desktop binary to sign, package,
or certify on Windows. Windows acceptance is therefore **browser** acceptance
(§3), which is what a Windows user actually runs.

---

## 3. Windows acceptance

The product is consumed on Windows through a Chromium browser (Chrome or Edge).
The relevant surfaces and their status:

| Surface | Status | Evidence |
| --- | --- | --- |
| Web app renders in Chromium at desktop viewport | pass | `chromium` project, 1280×720, 42/42 |
| Responsive layout 320 → desktop, no horizontal overflow | pass | `responsive` / `visual-regression` specs in the same run |
| Keyboard-only navigation, focus visibility, skip paths | pass | `keyboard.spec.ts` in the same run |
| Accessible names on every control | pass | `scripts/check_accessible_names.py` → exit 0 |
| PWA manifest served, icons resolve, installable | pass (see note) | `tests/e2e/example.spec.ts` PWA group; `workerMarketingRouting.test.ts` asserts `/manifest.json` 200 |
| Service worker registration and offline shell | present | `public/sw.js`, registered in `index.html` |

**Note on PWA icons.** `public/manifest.json` declares the canonical SVG mark
(`logo.svg`) at `sizes: "any"`. There are no PNG icon entries, and that is
enforced on purpose:
`scripts/check_design_skill_stack.mjs` fails the build if the manifest
references `/icons/icon-*` again. This session did **not** re-add PNGs: doing so
would contradict an intentional design decision recorded in that gate. The
residual risk is that a browser which still requires a raster icon for
install prompts (older Edge builds) may not offer installation — the app itself
is unaffected. Flagged, not changed.

---

## 4. Accessibility, keyboard and performance baseline

| Check | Command | Result |
| --- | --- | --- |
| Accessible name on every button/link/input | `node scripts/check-accessible-button-names.mjs` | exit 0 |
| axe-core scan across public pages | `tests/ux/accessibility.spec.ts` | pass, both engines |
| Keyboard reachability + focus visibility | `tests/ux/keyboard.spec.ts` | pass, both engines |
| Tap targets ≥ 44px | `tests/ux/tap-targets.spec.ts` | pass, both engines |
| No dead UI (handler-less buttons) | `scripts/check_dead_ui.py` | pass |
| Design constitution (token usage) | `npm run avenize:design-constitution` | pass |
| Production build | `npm run build` | success |

No performance regression was introduced by this session's changes: the added
work is one composed read (`business_cashflow`) that replaces a table scan the
page already performed, plus one extra `projects` query on the Tasks page
(bounded, indexed by `business_id`).

---

## 5. What a validator should run

```bash
# code
npx tsc -b --force
npx vitest run                                  # 1391 tests
npm run build

# browser (installs browsers first if needed)
npx playwright install chromium webkit
npx playwright test tests/ux --project=chromium --project="Mobile Safari"

# database (fresh PostgreSQL 15, from an empty database)
psql -f tests/database/ci_shim.sql
for f in $(ls supabase/migrations/*.sql | sort); do psql -v ON_ERROR_STOP=1 -f "$f"; done
psql -v ON_ERROR_STOP=1 -f tests/database/45_module_integration_acceptance.sql
```

Expected: `ALL MODULE INTEGRATION ACCEPTANCE CHECKS PASSED` and 84 UX tests
passing. To confirm the journey suite can actually fail, run it against a
database built without
`supabase/migrations/20261222170000_module_integration_closeout.sql`.
