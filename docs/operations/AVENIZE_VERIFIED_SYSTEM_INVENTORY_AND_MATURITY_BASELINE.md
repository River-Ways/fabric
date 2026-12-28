# Avenize Verified System Inventory & Initial Maturity Baseline

**Assessment date:** 2026-12-27  
**Repository baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227`  
**Assessment branch:** `governance/ads-gate-non-interference`  
**Assessment type:** Repository-evidence discovery; not a fresh provider-side production audit  
**Authority:** Subordinate to the Product Constitution, Excellence Constitution and existing governance/contract registries  
**Ads Gate:** Protected; no Ads Gate assets or controls were modified

## 1. Executive finding

The repository describes one Avenize web product, one Capacitor native shell derived from that web product, a Supabase backend, a Cloudflare Worker delivery layer, and a substantial set of repository-enforced governance, CI and production-verification controls.

The native mobile release document explicitly says there is exactly one mobile application: `android/` + `ios/`, package `com.avenize.app`, built from the web bundle. The previous Expo/React Native `mobile/` app was retired. Do not reintroduce or count it as an active product.

The repository's current deployment scripts and operations documentation identify Cloudflare Workers as the production serving path and describe Vercel as disabled/legacy. This is a repository finding, not a decision to reverse the later Vercel direction. It is an unresolved architecture and production-authority reconciliation item. No deployment, DNS, hosting, secrets or production traffic changes were made.

This inventory is a discovery baseline. It does not claim every repository component is deployed, healthy, customer-facing, independently tested or production certified.

## 2. Evidence and confidence rules

| Evidence class | Meaning | What it does not prove |
|---|---|---|
| Source present | Tracked source/configuration exists at the pinned repository SHA | Deployment, runtime invocation or customer availability |
| CI defined | Workflow/script declares a check | That the latest run executed or passed |
| Historical report | A dated repository report records a result | Current provider state or current release health |
| Provider verified | Fresh authenticated or public provider-side observation | End-to-end customer journey unless journey itself was exercised |
| Journey verified | A complete real/controlled journey passed with evidence | Other journeys or unrelated components |

All records below state the strongest evidence class available in this assessment. A source or historical record is not silently upgraded to a current production claim.

## 3. System inventory

| ID | System / boundary | Kind | Repository evidence | Initial status |
|---|---|---|---|---|
| SYS-WEB-01 | Avenize web application (React 19 + Vite) | Primary application | `package.json`, `src/App.tsx`, route/page imports, web build scripts | SOURCE PRESENT |
| SYS-MKT-01 | Public marketing/discovery HTML layer | Public web surface | GEO/AEO closeout describes static public discovery layer served by Worker; Worker routing source | SOURCE/HISTORICAL EVIDENCE; live routing NOT TESTED |
| SYS-NATIVE-01 | Avenize Capacitor mobile shell | Native distribution shell | `android/`, `ios/`, `capacitor.config.ts`, `docs/mobile/STORE_RELEASE_GATE.md` | SOURCE PRESENT; store/device acceptance NOT TESTED |
| SYS-DATA-01 | Supabase database, Auth, Storage and RLS | Backend/data platform | Supabase client, migration chain, contract registry, governance and production-verification scripts | SOURCE PRESENT; current provider state NOT RE-PROBED |
| SYS-EDGE-01 | Supabase Edge Functions | Backend execution/integration | `supabase/functions/`, edge inventory/deploy-plan scripts, production reports | SOURCE PRESENT; deployed inventory NOT RE-PROBED |
| SYS-JOBS-01 | Scheduled database/edge work | Background processing | Migration sources, pg_cron/pg_net references, webhook-delivery closeout | SOURCE/HISTORICAL EVIDENCE; current schedules NOT RE-PROBED |
| SYS-DELIVERY-01 | Cloudflare Worker and production delivery | Hosting/routing/security boundary | `cloudflare/worker.ts`, `wrangler.jsonc`, Cloudflare deployment and verification docs/workflows | REPOSITORY-DESIGNATED PRODUCTION PATH; fresh production probe NOT RUN |
| SYS-DELIVERY-02 | Vercel connection | Alternative/legacy deployment integration | `vercel.json`, deployment verifier, repository docs | REPOSITORY SAYS DISABLED/LEGACY; conflicts with later intended direction; no provider change |
| SYS-CI-01 | GitHub Actions CI and release workflows | Delivery automation | `.github/workflows/` including Cloudflare production and native mobile workflows | WORKFLOW SOURCE PRESENT; current run statuses NOT CHECKED |
| SYS-GOV-01 | Avenize governance/control plane | Engineering control system | `scripts/governance/avenize_governance.py`, `governance/enforcement-registry.json`, contract registry and health command centre | SOURCE PRESENT; no fresh full suite executed in this assessment |
| SYS-OBS-01 | Monitoring, error capture and platform operations | Operational observability | Platform operations/admin surfaces, error capture references, `scripts/engineering_health.py` | SOURCE PRESENT; live alert delivery/ownership NOT TESTED |
| SYS-ADS-01 | Ads Gate | Protected release workstream | `scripts/ads-readiness-gate.mjs`, package script and Ads-specific documentation/workflows | OUT OF SCOPE; protected and unchanged |

### Inventory interpretation

- `SYS-WEB-01` is the canonical product application; route count and route-level ownership need to be generated from the actual route declarations and compared with the existing route governance output.
- `SYS-MKT-01` is a public discovery/delivery surface, not a second application product.
- `SYS-NATIVE-01` is a shell/distribution target sharing the web product source, not an independent feature implementation.
- `SYS-DATA-01`, `SYS-EDGE-01` and `SYS-JOBS-01` must be reconciled with live Supabase inventories before deployment or operational maturity is claimed.
- `SYS-DELIVERY-01` and `SYS-DELIVERY-02` represent a decision conflict to resolve through the separately authorised hosting migration process. Do not promote Vercel, disable Cloudflare, or alter DNS under this assessment.
- `SYS-ADS-01` is not scored by this programme and must continue under its own acceptance criteria and release workflow.

## 3.1 Reproduced source inventories (repository baseline only)

### Web route declarations

A fresh extraction of `src/App.tsx` at the pinned repository baseline found:

| Measure | Reproduced result | Counting rule |
|---|---:|---|
| Literal JSX `<Route>` elements | 180 | Includes the single `appRoutes.map(...)` template element |
| Expanded route elements | 213 | Replaces that one map template with its 34 concrete legacy-path entries |
| Absolute-path route elements | 39 | Literal `path="/..."` declarations |
| Nested-path route elements | 140 | Literal relative child paths, including the `/app` index/children structure |
| Module-gated route elements | 74 | Elements wrapped by the `mg(module, ...)` helper |
| Explicitly `guarded(...)` route elements | 86 | Elements wrapped by the route error-boundary helper; this is not an independent authorization class |
| Explicit redirect elements | 20 | Literal route elements whose JSX includes `Navigate`; the 34 mapped legacy paths add 34 more redirects |

**Interpretation:** the historical summary of 139 routes / 74 module-gated / 53 member-guarded / 12 redirects is not reproduced by a simple source-declaration count. The 74 module-gated count does reproduce. The old 139 total and 53/12 classifications must therefore be treated as a different or stale counting model until its generator and semantics are reproduced. The 86 `guarded` count must not be called “member-guarded”: `guarded` supplies a route error boundary, while the parent `/app` route wraps its nested content in `RequireAuth`; module authorization is separately enforced through `RequireModule` and its server-side access check. The `/builder`, `/platform-ops`, and `/riverways-admin` routes also add an explicit `RequireAuth` wrapper and document platform-admin backend gates.

This is source inventory only. It does not test route resolution, actual user membership, module entitlements, RLS, platform-admin denial, or deployed route parity. No routes were changed.

### Edge Function manifest and deployment-plan limitations

The checked-in `supabase/constitution/edge-function-manifest.json` declares **36** function directory names and **14** frontend-referenced names. These are manifest counts, not a verified count of source directories or deployed functions.

The existing `scripts/governance/edge_function_deploy_plan.py`:
- reads the manifest and the generated `governance/edge_inventory.json` snapshot;
- carries a manually maintained `SECRET_HINTS` map for only 12 named functions, not the full 36-function manifest;
- reads the path `supabase/contract/verification_report.json` into `VERIFY` but does not use it in the shown planning logic;
- writes `governance/edge_deployment_plan.json` when executed; and
- emits a hard-coded dashboard cross-check narrative.

Accordingly, executing this script is not a read-only provider inventory operation and its output cannot independently establish current deployment state. It was not run. The manifest and plan need a source-directory reconciliation and a fresh, read-only provider inventory before “deployed”, “missing”, “unused” or “safe to retire” can be asserted. No function was deployed, disabled or deleted.

### Scheduled database work found in selected migration sources

The following schedules were identified by source inspection. This is a lower bound from selected migrations, not a complete schedule inventory and not evidence that the jobs currently exist in the provider database.

| Migration source | Named schedule(s) | Intended cadence | Intended work |
|---|---|---|---|
| `092_intelligence_cron_schedules.sql` | `avenize-refresh-metrics` | Every 15 minutes | Refresh governed business metrics |
| Same | `avenize-business-health` | At minutes 2, 17, 32, 47 hourly | Compute business health after metrics |
| Same | `avenize-data-quality-scan` | Hourly | Scan business data quality |
| Same | `avenize-recommendation-rules` | 5 minutes past each hour | Run recommendation rules after DQ scan |
| Same | `avenize-detect-customer-inactive` | Daily at 02:00 | Detect inactive customers |
| `20260925003000_due_event_automation.sql` | `avenize-reusable-processes` | Every minute | Emit overdue task events, run scheduled workflows, retry failed workflows |
| `20260928203000_webhook_delivery_dispatch.sql` | `avenize-webhook-delivery-dispatch` | Every minute | Dispatch pending webhook deliveries through Edge Function |
| `20261011140000_email_service_recovery_schedule.sql` | `avenize-email-service-recovery` | Every 5 minutes | Recover stale/ambiguous email event claims |

A separate source search also found a Paystack reconciliation schedule named `avenize-paystack-reconcile` in the September 2026 migration family; it is an additional source lead, not included in the eight-row table above. Several migrations guard scheduling on extension/Vault availability and some use `EXCEPTION WHEN OTHERS THEN NULL`; therefore source presence does not prove successful registration. Current `cron.job` rows, last-run history, failure state, secret readiness and target-function deployment remain NOT TESTED. No SQL was executed.

## 3.2 Live Supabase platform-administration boundary review

**Evidence class:** Fresh provider catalog inspection of the active project with the long-running Avenize migration history; read-only SQL only. No customer rows, allowlist entries, or credentials were retrieved. No database writes were executed.

### Confirmed controls

- `public.is_platform_admin()` is `SECURITY DEFINER`, has an explicit `search_path` ending in `pg_temp`, is not executable by `anon`, and is executable by `authenticated`. Its body compares the caller's `auth.uid()` email to `public.platform_admins`; it does not inspect business role or staff ownership.
- `public.platform_admins` has RLS enabled. Browser roles have table privileges, but the live SELECT and ALL policies are gated by `is_platform_admin()`. A non-platform customer therefore cannot read or modify the roster through those policies. This is more precise than describing the table as “service-role-only”: authorised platform admins can manage it under the current policy.
- The canonical live River Ways roster is `platform.riverways_admins`. RLS is enabled, browser roles have no direct SELECT/INSERT privilege, and the visible self-read policy is limited to `user_id = auth.uid()` and `active = true`. The legacy `public.riverways_admins` table remains separately present with a deny-all authenticated policy.
- `public.is_riverways_admin(uuid)` is a `SECURITY DEFINER` helper with a default argument of `auth.uid()`; authenticated callers can execute it. The inspected privileged RPCs that pass an explicit user ID pass `auth.uid()`, while other readers use the no-argument default. No inspected downstream privileged RPC accepted a caller-supplied arbitrary target ID as its authorization subject.

### Findings requiring follow-up

| Finding | Status | Impact / next action |
|---|---|---|
| The helper `is_riverways_admin(uuid)` accepts an explicit UUID and returns whether that UUID is on the River Ways roster. | REVIEW REQUIRED | This exposes an admin-membership boolean oracle to authenticated callers who know/guess a user UUID. It does not by itself impersonate that user, and inspected downstream privileged RPCs bind the check to `auth.uid()`. Consider removing the argument from the client-callable signature or rejecting non-self IDs, while preserving service-role provisioning needs. The live definition is not yet reconciled to a tracked source migration; do not patch production from this observation alone. |
| `public.platform_ops()` is `SECURITY DEFINER` and internally gates on `is_platform_admin()`, but live EXECUTE is revoked from `authenticated` (and `anon`). The tracked SPA's `fetchPlatformOps()` directly calls `supabase.rpc('platform_ops')`. | FUNCTIONAL BLOCKER / NOT A CUSTOMER ACCESS BYPASS | The current authenticated SPA cannot load this RPC, including for a platform operator. Reconcile whether this page is retired or the grant was revoked unintentionally. Do not restore EXECUTE until the live function's complete authorization and intended product ownership are reviewed. |
| The live River Ways roster is in the `platform` schema, while older tracked migrations and documentation also describe `public.riverways_admins`. | SCHEMA DRIFT | Keep both schemas distinct in future tests and migration reconciliation; do not treat the legacy public table as the canonical roster. |
| The explicitly named `avenize-staging` project has only three recorded migrations in its provider ledger, compared with the long-running project’s extensive migration history. | ENVIRONMENT PARITY NOT ESTABLISHED | Do not use staging as a production-parity certification environment until its migration/schema baseline is reconciled. |

### Regression coverage added to the repository

- Added `tests/database/44_platform_admin_boundary.sql` using a synthetic local customer-owner fixture. It verifies that business ownership does not confer either platform role, the legacy allowlists cannot be read or self-modified, the canonical `platform.riverways_admins` roster is checked when present, and privileged dashboard RPCs deny ordinary owners.
- Added suite 44 to `scripts/verify-local-ci.sh`.
- The test deliberately treats a revoked `platform_ops()` EXECUTE grant as a secure denial rather than a customer-access failure; its resulting dashboard usability problem is tracked separately above.
- **Execution status: NOT TESTED.** The new SQL suite has been committed but was not run against the local disposable database or production. Provider catalog inspection is not a substitute for behavioural tests using a real customer actor and a River Ways operator actor.

No production grants, allowlist rows, database functions, RLS policies, customer data, Ads Gate controls or production settings were changed.

## 4. Critical journey inventory

The following journeys are derived from the existing Launch Gate and product architecture. This is a journey discovery list, not a claim that each currently passes in production.

| ID | Journey | Systems in path | Current evidence / gap |
|---|---|---|---|
| JRN-AUTH-01 | Public acquisition → signup → email verification → onboarding → first workspace | Marketing surface, web app, Auth, database, email delivery | Launch Gate contains code-level paths; live authenticated matrix remains a separate requirement |
| JRN-AUTH-02 | Existing user sign-in → membership resolution → correct workspace | Web app, Auth, staff/membership data, tenant RLS | Canonical membership model and auth gates exist; fresh real-user production matrix NOT TESTED here |
| JRN-SEC-01 | Business user access → server-side role/tenant authorization | Web app, Auth, RLS, guarded RPCs | Contract registry defines tenant ownership and platform-admin boundaries; complete current adversarial suite NOT RUN here |
| JRN-MONEY-01 | Pricing → checkout → provider webhook → payment ledger → subscription → entitlement | Web app, Edge Functions, provider, database, entitlement gates | Launch Gate documents code/DB controls; real paid transaction/refund proof remains a distinct acceptance item |
| JRN-OPS-01 | User action → persisted business event → metrics/health/recommendation | Web app, database, triggers/RPCs, analytics/intelligence | Components and contracts documented; end-to-end data lineage/freshness proof NOT TESTED here |
| JRN-COMMS-01 | Notification/email dispatch → provider delivery → status/retry | Web app, database, Edge Functions, email provider | Historical closure evidence exists; fresh provider delivery and failure-recovery exercise NOT RUN here |
| JRN-MEET-01 | Create/join meeting → participant/media/capture lifecycle → report | Web app, Edge Functions, database, storage, device permissions | Feature/contracts exist; full cross-platform production journey NOT TESTED here |
| JRN-MOBILE-01 | Web source → Capacitor sync → Android/iOS build → device/store acceptance | Web app, Capacitor, Android/iOS toolchains, stores | CI build workflows exist; store/device certification explicitly deferred in Launch Gate |
| JRN-ADMIN-01 | River Ways authorized operator → platform administration | Web app, Auth, server-side allowlists/RPCs, platform data | Contract registry distinguishes River Ways/platform admin from customer business roles; current negative tests must be included in fresh certification |

### Journey invariants

- A customer/business owner must never become a River Ways platform administrator merely by signup, ownership or subscription.
- Authorization must be enforced server-side; hiding a route or button is not sufficient.
- Payment success and paid entitlement must derive from verified provider events and the canonical ledger/subscription model, not browser claims.
- A journey is not production-verified until its deployed build, environment, actor class and persisted outcome are identified in evidence.
- Do not use fabricated customers, payments or transactions as proof.

## 5. Initial maturity baseline

This assessment assigns only levels supported by the evidence collected. It does not infer L3 from the existence of tests, L4 from a deployment workflow, or L5 from a dashboard.

| System | L1 Inventory | L2 Design | L3 Verified | L4 Production validated | L5 Continuous assurance | Baseline conclusion |
|---|---|---|---|---|---|---|
| Web application | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |
| Public marketing surface | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |
| Capacitor mobile shell | PASS (single shell identified) | PARTIAL (store gate exists) | PARTIAL (CI build paths exist; results not checked) | NOT TESTED | NOT TESTED | L1; verification evidence incomplete |
| Supabase data/Auth | PARTIAL | PASS (contract/RLS model documented) | PARTIAL (governance and historical evidence exist; fresh suite not run) | NOT TESTED | NOT TESTED | L2 design evidence; current production validation pending |
| Edge Functions | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |
| Scheduled jobs | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |
| Cloudflare delivery | PARTIAL | PASS (deployment/verification design exists) | PARTIAL (verification scripts exist; current run not performed) | NOT TESTED | NOT TESTED | L2 design evidence; live certification pending |
| Vercel alternative | PASS (legacy path identified) | FAIL/CONFLICT (repo says disabled; later intended hosting direction differs) | NOT TESTED | NOT TESTED | NOT TESTED | Decision reconciliation BLOCKED |
| CI/release automation | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |
| Governance/control plane | PASS (canonical scripts/registry identified) | PASS (rule registry and hierarchy exist) | PARTIAL (source exists; no fresh full run) | NOT TESTED | NOT TESTED | L2; current enforcement execution needs evidence |
| Observability | PARTIAL | PARTIAL | NOT TESTED | NOT TESTED | NOT TESTED | L1 incomplete |

A PASS in a lower-level cell means the minimum evidence for that dimension was found in the repository. It does not imply the whole system has achieved that maturity level. Overall system level is capped at the lowest required dimension and critical dependency.

## 6. Material findings and risk register

| Risk ID | Finding | Severity | Required next action | Change boundary |
|---|---|---|---|---|
| RSK-DEP-001 | Repository production docs/scripts designate Cloudflare; later intended direction identifies Vercel as target. | HIGH | Reconcile intended target, current provider state, migration prerequisites and rollback in a separate hosting decision record. | No DNS, production promotion, disablement or provider mutation here |
| RSK-CI-001 | `.github/workflows/mobile-native.yml` declares `contents: write` and a job that can commit generated native files/lockfile back to `main`. | HIGH | Independently review whether this write-back is still necessary, its branch/event guards, required approvals and supply-chain exposure. | Do not modify workflow in this programme until impact assessment and owner review |
| RSK-MOB-001 | Mobile-native CI creates QA/debug and simulator artifacts; store/device acceptance is explicitly deferred. | MEDIUM | Complete real-device, privacy, permission, signing, billing-policy and store submission certification after web production closeout. | No store release implied |
| RSK-EVID-001 | Multiple repository reports contain dated or conflicting production snapshots. | HIGH | Create a current evidence refresh from provider-side sources and label historical reports accurately; do not merge their numbers. | No claim of current health from stale documents |\n| RSK-EDGE-001 | The checked-in edge inventory probe contains a hard-coded dashboard snapshot dated 2026-08-25 and self-calibrates by fetching the public app bundle. Its output is not a fresh provider inventory unless re-run successfully and reconciled with the current dashboard/API. | HIGH | Replace the historical snapshot with a clearly timestamped provider query or human-reviewed evidence; keep unknown/probe-failed distinct from missing and deployed. | Do not run a probe that writes generated inventory into the branch until its inputs, output path and evidence handling are reviewed |
| RSK-JRN-001 | Core journeys span multiple systems; code presence does not prove persisted real-user outcomes. | HIGH | Run controlled, authorised journey suites and record exact build/environment/actor/outcome. | No fabricated customer/payment proof |
| RSK-OBS-001 | Monitoring source exists but current alert delivery, on-call ownership, SLOs and response exercises were not verified in this assessment. | MEDIUM | Identify owners, validate alert path and establish measured baselines before setting numeric SLOs. | No invented targets |
| RSK-ADS-001 | Ads Gate is a protected release dependency. | CRITICAL | Preserve its separate critical path, evidence, checks and approvals. | No Ads Gate changes |

## 7. Control and workflow reconciliation

The following existing controls should be reused rather than duplicated:

| Control | Existing implementation | Framework treatment |
|---|---|---|
| Canonical business/data contracts | `AVENIZE_CONTRACT_REGISTRY.md`, `supabase/contract/production_contract.json` | Use as source of truth; link system/journey evidence to contract IDs |
| Governance enforcement | `scripts/governance/avenize_governance.py`, `governance/enforcement-registry.json` | Extend only when a real uncovered requirement is demonstrated |
| Engineering health aggregation | `scripts/engineering_health.py` | Reuse as initial health summary; its component statuses must retain provenance |
| Production verification | `scripts/verify-production.sh`, `scripts/e2e-production.sh`, provider-specific verifiers | Require fresh run identities and environment details |
| Web/mobile build | `package.json`, `.github/workflows/mobile-native-build.yml`, `.github/workflows/mobile-native.yml` | Distinguish build success from device/store acceptance |
| Launch acceptance | `LAUNCH_GATE.md` | Map journeys to existing gate rows; do not create a competing launch gate |
| Ads readiness | `scripts/ads-readiness-gate.mjs` and Ads-specific records | Explicitly excluded from framework mutation |

## 8. Next implementation sequence

1. **Reconcile route inventory:** derive routes from `src/App.tsx` and existing route registries, then classify public/authenticated/member/module/admin access. Preserve the existing route count and gate outputs as the authoritative baseline only after reproducing them.
2. **Reconcile Edge Function inventory:** compare tracked `supabase/functions/` source with fresh provider deployment inventory; classify active, retired/tombstone, undeployed, scheduled and credential-blocked functions.
3. **Reconcile data and scheduled work:** compare migrations, live migration ledger, schema/RPC inventory, triggers, pg_cron jobs, storage buckets and event consumers. Do not apply migrations or mutate data as part of discovery.
4. **Reconcile deployment authority:** document the Cloudflare-versus-Vercel discrepancy and obtain an explicit target decision through the existing hosting migration workflow.
5. **Map critical journey tests:** link each journey above to existing unit, integration, E2E, RLS attack, payment, production and mobile acceptance suites.
6. **Run a fresh non-Ads engineering baseline:** execute only scoped, read-only or local checks; report exact results, missing credentials and external blocks.
7. **Create owner-backed remediation work:** rank P0/P1 gaps by customer/business harm, dependencies and reversibility. Do not create new services or broad refactors without a measured need.

## 9. Assessment limitations

- This assessment used repository files at the pinned main baseline and the dedicated governance branch. It did not query GitHub Actions run history, Cloudflare account state, Vercel deployment state, Supabase provider state, app-store consoles or live customer data.
- It did not execute the full test suite, production verification, mobile builds or Ads Gate checks.
- Several source documents are historical and explicitly date their snapshots. They are not treated as current production proof.
- The branch itself contains only additive governance documentation. No production system, customer data, provider setting, workflow or Ads Gate asset was changed.

**Current conclusion:** Avenize has substantial source-level architecture and governance foundations, but no honest programme-wide L3/L4/L5 certification can be assigned from this repository-only pass. The next maturity gain comes from reproducing the inventories and linking existing automated controls to real runtime evidence—not adding another constitution or another dashboard.


## 10. Live authorization reconciliation — 2026-12-27

Read-only catalog and migration-ledger inspection was performed against Supabase project `kgsgqvatyleetyquffya`. No user rows, roster entries, secrets or production data were read, and no database writes were performed.

### 10.1 River Ways admin identity gate

- The live catalog exposes `public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())` as a `SECURITY DEFINER` function.
- `authenticated` and `service_role` can execute it; `anon` cannot.
- Its body checks whether the supplied UUID is present and active in `platform.riverways_admins`. It does not constrain a non-null `p_user_id` to `auth.uid()`.
- Therefore an authenticated user who knows another user's UUID can query that user's River Ways administrator membership. This is an identity/membership oracle. It is not, by itself, proof of a privilege-escalation path.
- The tracked source migration `20260821000000_riverways_admin.sql` defines a no-argument `is_riverways_admin()` function and grants it to authenticated users. The live migration ledger additionally contains `20260821101911`, `20260821105920` and `20260821110438` entries, but matching source files were not retrievable from the pinned repository revision. This is a source/ledger reconciliation gap, not permission to patch production from the observed definition.
- The live catalog also confirms the canonical `platform.riverways_admins` roster has RLS enabled and no direct browser-role SELECT/INSERT privilege. Its self-read policy is restricted to the caller's own active row.
- The tracked source defines a no-argument client gate. Regression `tests/database/45_riverways_admin_identity_oracle.sql` now permits either that no-argument contract or a single UUID overload whose authenticated path explicitly binds the requested UUID to `auth.uid()`; it also requires authenticated-only execution, SECURITY DEFINER and an explicit safe search path with `pg_temp` last. It has not been run.

**Required remediation:** recover and reconcile the missing migration source, then create a tracked forward migration that removes the caller-supplied UUID oracle. Prefer the no-argument authenticated self-check; if internal compatibility requires the UUID signature, explicitly bind authenticated callers to `auth.uid()` and separately verify the service-role provisioning contract. Before applying anything, enumerate every live dependency and validate the complete migration chain in a disposable local database.

### 10.2 Platform operations dashboard RPC

- Live `public.platform_ops()` remains defined as `SECURITY DEFINER` and checks `is_platform_admin()` internally before returning aggregate platform health.
- Its live ACL grants execution only to the database owner; neither `authenticated` nor `anon` can execute it.
- The tracked migration `20260909235900_production_security_surface_followup.sql` explicitly revokes execution from `anon` and `authenticated` for a protected RPC list that includes `platform_ops`. The live migration ledger has a corresponding production security-surface follow-up entry.
- The tracked SPA still exposes `/platform-ops` and calls `supabase.rpc('platform_ops')`. This is a frontend/backend contract mismatch: the UI cannot successfully load this RPC with the current browser grants.
- The RPC's internal `is_platform_admin()` gate is not a substitute for the River Ways roster boundary. The exact intended operator allowlist and whether this legacy page should be consolidated into the River Ways Admin Control Plane must be decided before changing its route or permissions.

**Required remediation:** treat `/platform-ops` as a known inaccessible legacy surface until the control-plane decision is made. Do not restore browser execution with a broad grant. Prefer consolidating the required aggregate operational view into the River Ways-only console through a new, explicitly River Ways-gated contract, or retire the legacy route after route and navigation impact analysis.

### 10.3 Verification and change boundary

- Catalog and migration-ledger queries were read-only.
- No production SQL, grants, migrations, allowlist changes, data mutations or deployment changes were made.
- The new identity-oracle regression is wired into `scripts/verify-local-ci.sh` as suite 45. It is NOT TESTED pending a disposable Postgres:15 run with the full tracked migration chain.
- This work did not modify Ads Gate source, tests, criteria, evidence, consent/tracking, payment proof paths, Ads-specific workflows, hosting, DNS or production traffic.


### 10.4 Operator surface consolidation

The tracked frontend has three separate platform-oriented paths: `/builder`, `/platform-ops` and `/riverways-admin`. The River Ways Admin Control Plane already contains operations, accounts, users, organizations, billing, payments, security, errors, self-healing, analytics and governance sections, with a client gate backed by `is_riverways_admin()` and server-side RPC checks.

The legacy `/platform-ops` route was therefore changed on the isolated branch to redirect to `/riverways-admin?section=operations`. Its dedicated lazy-loaded page is no longer routed or imported by `src/App.tsx`. This avoids sending authenticated customers to a second operator surface whose central `platform_ops()` RPC is intentionally unavailable to browser roles. The old page source remains in the repository for now; no backend grants were restored.

The feature registry and observability/architecture documentation now identify `/platform-ops` as a legacy redirect. `/builder` remains a separate legacy platform surface pending a complete permission and capability comparison; it was not redirected because its feature set and server-side contract have not yet been reconciled with the River Ways console.

**Verification status:** source changes were fetched back from GitHub and inspected. No route/browser test, typecheck, lint, build or production session was run. This is an implementation change on the isolated branch only, not a production release.


### 10.5 Identity oracle dependency and Builder Dashboard boundary

A follow-up dependency query identified two live RLS policies that explicitly call `is_riverways_admin(auth.uid())`:

- `platform.account_type_assignments` — policy `riverways_admin_account_type_read`
- `platform.riverways_admin_audit` — policy `riverways_admin_audit_read`

This means dropping the UUID signature outright would break existing policy dependencies. The safe correction is to preserve the current UUID signature for compatibility but make it self-binding whenever `auth.uid()` is non-null. The function should only honour a caller-supplied different UUID when there is no authenticated user identity and the caller has the separately restricted service-role EXECUTE grant. The existing ACL denies `anon`, while authenticated users retain the self-check needed by the browser console and RLS policies.

The new runtime regression now inserts two synthetic identities and one synthetic River Ways roster entry inside a transaction, then exercises the function as the `authenticated` role with simulated JWT subjects. It asserts:
- a customer cannot probe the synthetic administrator's UUID;
- a customer cannot self-assert River Ways membership;
- an administrator can verify their own membership;
- an administrator cannot query another identity's membership.

The fixture is rolled back. The test has not been executed yet.

The Builder Dashboard is a separate unresolved consolidation item:
- `/builder` calls `public.builder_dashboard()`, which is currently authenticated-callable but internally checks `public.is_platform_admin()`.
- `is_platform_admin()` checks the separate `public.platform_admins` email allowlist, while the River Ways Control Plane uses `public.is_riverways_admin()` and `platform.riverways_admins`.
- The dashboard contains onboarding conversion, cross-business module adoption and sector-by-module adoption. The River Ways Analytics tab already contains DAU/WAU/MAU, signups, organizations, module touches and AI activity, so there is a meaningful but incomplete overlap.
- Do not redirect or embed the Builder Dashboard until its server-side authorization is aligned to the River Ways roster and its unique analytics are integrated without exposing business PII. This requires a tracked forward migration and a UI integration change.

**Tooling constraint:** this environment has no Supabase CLI, Docker or psql, and cannot resolve GitHub from the local container. Therefore no new migration was generated with `supabase migration new`, no disposable Postgres was started, and no SQL test was executed. The SQL migration remains a BLOCKED implementation item rather than being fabricated or applied directly to production.


### 10.6 Builder Dashboard live dependency reconciliation — 2026-12-28

A second read-only catalog inspection expanded the Builder Dashboard blocker:

- Live \`public.builder_dashboard()\` is \`SECURITY DEFINER\`, authenticated-callable, and currently authorizes with \`public.is_platform_admin()\`, not the canonical River Ways roster helper.
- Its body invokes \`public.onboarding_conversion()\`, \`public.usage_cross_business_adoption()\` and \`public.sector_module_usage()\`.
- The live catalog contains \`onboarding_conversion()\` and \`sector_module_usage()\`, but \`to_regprocedure('public.usage_cross_business_adoption()')\` is \`NULL\`; a catalog search also found no relation with that name. The live \`usage_events\` and \`user_workspace_selections\` tables do exist.
- The historical source migration \`20260101000007_usage_telemetry.sql\` defines the missing aggregate over \`usage_events\` and revokes browser-role execution. \`20260101000012_builder_dashboard.sql\` calls it as one of the protected aggregates. The live dashboard therefore has a missing runtime dependency in addition to its separate legacy authorization gate.
- The missing function is not to be exposed to browser roles. The intended repair is to restore the aggregate as a \`SECURITY DEFINER\` routine with explicit safe search_path, revoke \`PUBLIC\`, \`anon\` and \`authenticated\`, and grant only the intended privileged caller(s). The aggregate must remain count-only and must not return business identifiers or row-level data.
- The dashboard authorization must be switched to \`public.is_riverways_admin()\` so River Ways Admin and Builder Dashboard use one server-side operator identity source. Do not merge the two UI surfaces until the unique Builder metrics are surfaced in the River Ways Analytics tab and validated.

Regression suite 45 was extended to require:
- \`builder_dashboard()\` to call \`is_riverways_admin()\`;
- the protected \`usage_cross_business_adoption()\` dependency to exist;
- browser roles to lack EXECUTE while \`service_role\` retains its intended grant;
- the synthetic River Ways administrator to receive an authorized, aggregate-only Builder Dashboard response.

The CI database job was updated to execute suites 44 and 45 after the existing migration/runtime tests. The workflow file change is commit \`4fb5851\`; test contract extensions are commits \`c2dffb9\` and \`ef0a2fe\`. These tests have **not yet run** on the updated branch head, so the result remains NOT TESTED.

### 10.7 CI evidence snapshot — 2026-12-28

The latest completed PR workflow evidence available at assessment time is for the prior branch head \`cb4fe09a74a7cb969433cb9af218b210084739ce\`, before the new database test steps were added:

- In the CI workflow, Type Check, Lint, Unit Tests, Schema Drift Check, UX Gate, and Migrations Apply Clean completed successfully. The migration replay and existing database regressions passed in that run, but suites 44 and 45 were not yet wired into that run.
- Edge Functions Type Check failed because Deno reported a remote dependency integrity mismatch against the checked-in lockfile.
- UI/UX Constitution failed its R5 dead-page-modules check (one finding). Build and E2E jobs were skipped because upstream jobs failed.
- Other completed workflow failures included dependency audits/Semgrep, the brand constitution gate, operationalization's uncommitted-generated-changes guard, and additional schema-drift checks for a silent action handler, stale governance/contract artifacts and a cross-module journey regression.
- These are observed repository-wide failures. Their causality relative to this PR has not been established; no main-branch comparison was available in this assessment. Do not label them pre-existing or attribute them to this PR without a controlled baseline comparison.

At branch head `4d0869c23332dd278c9711990b69866cd42e6b22`, CI run `52256031356` started. At the latest check, its `Migrations Apply Clean` job was queued, so suites 44 and 45 had not yet executed. Edge Functions Type Check had failed on the Deno lockfile integrity mismatch and UI/UX Constitution had failed at the R5 dead-page-modules check; other workflow runs were queued/in progress or had reported failures. No final CI conclusion is recorded here. No local Supabase CLI, Docker or psql is available in the current execution environment; local GitHub DNS resolution also fails. The forward migration has therefore not been generated through \`supabase migration new\`, and no disposable database test has been run.

No production SQL, grants, admin roster entries, customer data, secrets, provider configuration, DNS, hosting or traffic were changed. Ads Gate source, criteria, evidence and release state remain untouched.

### 10.8 Regression harness correction and legacy page retirement — 2026-12-28

The first execution of suite 44 in the clean-migration CI job stopped at the platform-admin allowlist read assertion. The test attempted a direct count query against public.platform_admins; the database correctly denied the table privilege before RLS could return an empty result. The assertion was therefore testing an exception path as if it were a zero-row path.

The test now accepts either safe database behavior:
- table-level privilege denial (insufficient_privilege); or
- a permitted query filtered to zero rows by RLS.

Any returned row remains a hard failure. This is a test correction only; no grants or RLS policies were changed. The correction is committed in 86cc550 and has not yet been executed by CI.

The UI constitution failure identified src/pages/PlatformOpsDashboard.tsx as an unimported/dead page. The /platform-ops route already redirects to /riverways-admin?section=operations, and the component had no remaining runtime import. The retired component and its stale design-baseline entry have now been removed in commits 8f621de and c9d62b6. This removes dead code rather than suppressing the R5 check.

Current PR head at the time of this addendum was 86cc55055feab85fc9de99b44641e34944f55d38. No workflow run has yet been created for that head, so both corrections remain NOT TESTED. The previous CI retry on 4d0869c failed suite 44 at the old assertion; its later jobs were cancelled after the migration job failed. The new suite 45 expectations remain deliberately red until the tracked forward migration aligns the Builder Dashboard gate and restores its protected aggregate dependency.


### 10.9 Authorization overload compatibility and current catalog truth — 2026-12-28

A focused read-only query against the long-running Supabase project (kgsgqvatyleetyquffya) clarified the exact live signature shape:

- The live catalog has exactly one public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid()) function. It does not have a separately registered zero-argument overload. PostgreSQL resolves the frontend's zero-argument call through the UUID function's default argument.
- Two live RLS policies call the UUID signature explicitly: platform.account_type_assignments.riverways_admin_account_type_read and platform.riverways_admin_audit.riverways_admin_audit_read. The UUID signature must remain available.
- The current UUID function's body uses coalesce(p_user_id, auth.uid()) without rejecting a mismatched authenticated UUID. Its search_path includes application schemas before pg_temp; the function is SECURITY DEFINER. This confirms the membership-oracle defect.
- The live canonical roster columns are platform.riverways_admins(user_id uuid, active boolean, mfa_required boolean, created_at timestamptz, updated_at timestamptz).
- Live builder_dashboard() is SECURITY DEFINER and authenticated-callable, but it still checks public.is_platform_admin(). Its configured search_path includes pg_temp last. It calls the missing public.usage_cross_business_adoption().
- Live public.usage_events includes business_id, staff_id, module_key, occurred_at and a nullable context jsonb column. The restored aggregate must select only the minimal module/count fields and must never return business identifiers or context.
- The source migration 20260101000012_builder_dashboard.sql defines the original Builder Dashboard behind the legacy platform allowlist. The source migration 20260101000007_usage_telemetry.sql defines the count-only cross-business aggregate. The final blanket-grant reconciliation migration explicitly revokes PUBLIC, anon and authenticated and grants the three aggregate functions to service_role; preserve this ACL model.

The safe forward compatibility shape is now explicit: replace the UUID function without a default argument (so the RLS policy signature is preserved), and add a separate no-argument function for the PostgREST frontend call. The no-argument function delegates to the UUID function with auth.uid(). Both functions must be SECURITY DEFINER only because the canonical roster is intentionally inaccessible to browser roles, must use an empty search_path with schema-qualified references, and must revoke PUBLIC/anon execution while granting only the required authenticated self-check. The UUID body must reject an authenticated target UUID different from auth.uid(). This avoids the ambiguous function resolution that would result from retaining the UUID default while adding a no-argument overload.

Suite 45 was updated in commit 1eb13308a1db6594cae46e73c4415141c5cca3b1 to require two explicit signatures, no UUID default argument, secure search paths on both functions, and the existing aggregate ACL. The test now reflects the intended final API shape rather than the current live catalog. It has not yet completed in CI.

CI run 52259043931 was created for this branch head; the CI jobs were queued at the latest check. No database migration has been generated or applied. The local environment still lacks Supabase CLI, psql and Docker; the staging project's migration history is not equivalent to the long-running project's history, and a paid Supabase branch has not been created. Do not substitute either staging or the long-running project for a disposable clean-migration test database.

No provider writes, migration ledger changes, admin roster mutations, customer data changes, Ads Gate changes, secrets, DNS, hosting or production traffic changes were made.


### 10.10 Forward authorization and Builder Dashboard migration authored — 2026-12-28

A forward migration has now been committed to the PR branch as `supabase/migrations/99999999999999_riverways_admin_identity_and_builder_dashboard.sql` (commit `bdec294b9eb8035127fdeaad47ffe4307ebdeabd`).

It implements the intended compatibility boundary:
- Replaces `is_riverways_admin(uuid)` without a default argument, preserving the signature used by the two existing RLS policies.
- Rejects a mismatched target UUID for authenticated callers; trusted server context can still evaluate an explicit UUID.
- Adds the separate no-argument `is_riverways_admin()` PostgREST entry point, delegating with `auth.uid()`.
- Applies an explicit search_path with `pg_temp` last to both SECURITY DEFINER membership functions.
- Restores `usage_cross_business_adoption()` as a count-only, 30-day aggregate and revokes execution from PUBLIC, anon and authenticated, granting service_role only.
- Replaces Builder Dashboard authorization with the canonical `is_riverways_admin()` gate while preserving its aggregate-only response contract.

The migration was authored from the historical source and a read-only live catalog inspection. It has **not** been applied to any Supabase project and has **not** yet passed a clean migration replay or suites 44/45. The long-running project remains unsuitable as a disposable test target; no new paid branch was created. The next proof requirement is a clean disposable PostgreSQL replay that exercises the migration plus suites 44 and 45. Until then this is IMPLEMENTED IN SOURCE / NOT TESTED / NOT APPLIED.

The latest PR CI run for the preceding head showed Lint, Design Constitution and Anti-Slop Release Gate passing; other CI jobs were still queued. Repository-wide workflow failures also appeared in launch security, dependency/Semgrep, operationalization, brand and preview workflows. Their relationship to this PR is unproven. The new migration commit had no workflow run visible at the first post-commit poll.

No production SQL, grants, admin roster entries, customer data, secrets, provider configuration, DNS, hosting or traffic were changed. Ads Gate source, criteria, evidence and release state remain untouched.


### 10.11 Supabase RPC compatibility correction — 2026-12-28

The first forward-migration draft introduced separate zero-argument and UUID overloads for `public.is_riverways_admin`. Before certification, current Supabase database-function guidance was checked and explicitly cautions that overloaded function names are not reliably supported through its API. That draft was superseded and removed.

The corrected migration is `supabase/migrations/20261228190000_riverways_admin_identity_and_builder_dashboard.sql`:
- It drops the legacy zero-argument function from the clean migration chain without `CASCADE`, then restores exactly one UUID signature with `DEFAULT auth.uid()`. This preserves existing no-argument RPC call behavior while retaining the UUID signature required by the two live RLS policies.
- The function rejects any authenticated target UUID different from `auth.uid()`; trusted server context may still evaluate an explicit UUID.
- Security-definer functions now use an empty `search_path`, with schema-qualified application relations and functions.
- The count-only aggregate and River Ways-roster-gated Builder Dashboard changes remain as described in 10.10.
- Suite 45 now asserts exactly one function signature with the default argument, empty search_path, authenticated self-binding, browser-role execution denial for the protected aggregate, and the synthetic customer/admin behavior.

This correction is committed in migration commit `8b4adf2` and test commit `8dbd339`. The earlier overload migration was deleted. The branch still requires clean migration replay and suite 45 execution; neither is certified. The repository environment does not provide Supabase CLI, so the migration file was committed through the GitHub file interface using the repository's timestamped migration naming convention rather than generated by `supabase migration new`. This process deviation is recorded and must be reconciled by the next CLI-enabled clean migration validation.

No database migration was applied to any Supabase project. No production or staging data, admin roster, grants, secrets, DNS, hosting or traffic were changed. Ads Gate remains untouched.


### 10.12 Final single-signature migration shape and hardened regression assertions — 2026-12-28

The migration was reviewed against the actual historical clean-chain source:
- `20260821000000_riverways_admin.sql` creates the legacy zero-argument `public.is_riverways_admin()`.
- The live long-running project instead has the UUID signature with a default argument, and two RLS policies depend on that UUID signature.
- Supabase's current database-function guide warns against overloaded function names through its API.

The final forward migration therefore drops only the legacy zero-argument function (without `CASCADE`) and then creates/replaces exactly one `public.is_riverways_admin(uuid DEFAULT auth.uid())` function. The SQL body self-binds authenticated callers and retains explicit UUID checks for the two RLS policies. This keeps the existing no-argument RPC call pattern through the default argument without registering a second overload.

A final source review also changed all three SECURITY DEFINER routines in this migration—the membership helper, cross-business aggregate and Builder Dashboard—to an empty search_path, with schema-qualified application relations/functions. Suite 45 now asserts:
- exactly one function named `is_riverways_admin`;
- UUID signature and `auth.uid()` default argument;
- rejection of authenticated mismatched UUIDs;
- empty search_path for all three SECURITY DEFINER routines;
- browser roles cannot execute the cross-business aggregate, while service_role can;
- synthetic customer/admin runtime behavior and aggregate-only Builder Dashboard output.

Latest source commits: migration hardening `a776242`; regression assertions `c4dd540`. CI must be evaluated against the latest branch head, not the earlier cancelled runs. The migration remains NOT TESTED / NOT APPLIED pending a clean migration replay. The Supabase CLI is unavailable in this environment; the timestamped migration was authored through the GitHub file interface and that deviation from the CLI-generated workflow remains documented for CLI-enabled validation.

No live database, admin roster, customer data, secrets, DNS, hosting or production traffic were changed. Ads Gate remains untouched.


### 10.13 Migration ordering and clean-chain roster reconciliation — 2026-12-28

A further source-chain review found two issues that required correction before replay:

1. The dated migration prefix `202612...` sorts **before** `998_create_all_missing_tables.sql` under this repository's lexical migration ordering. Since 998 broadly re-grants function/table privileges, the security repair must sort after the existing z-prefixed closure migrations. The dated draft was removed and replaced by `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_riverways_admin_identity_and_builder_dashboard.sql` (26 leading `z` characters), which sorts after the repository's current longest z-prefixed migrations (25 leading `z` characters).
2. The canonical `platform.riverways_admins` table exists in the live catalog but its original source migration is absent from the repository snapshot. The schema manifest only records the legacy public roster. The forward migration now creates the verified five-column canonical roster idempotently when absent, enables RLS, creates the same active-self-read policy observed in the live catalog, and revokes direct browser-role table privileges. The membership helper reads it as SECURITY DEFINER.

The final migration now runs after 998 and the other existing z-prefixed closures, so its revocations cannot be undone by the blanket grants. It also removes the legacy zero-argument helper before installing the single UUID/default-argument function. The aggregate is count-only and remains unavailable to browser roles; Builder Dashboard is River Ways-roster-gated and aggregate-only.

Latest source commits for this continuation include migration creation `35033af`, migration replacement/deletion `bd2d125`, and regression test extension `9d52c70`. CI run `52262367279` (CI #13935) and Schema Drift run `52262367195` were queued at the latest poll. The clean migration job and suites 44/45 have not yet produced a result. No database was changed; the Supabase CLI remains unavailable, so migration generation still needs CLI-enabled reconciliation.

No customer data, admin roster entries, provider settings, secrets, DNS, hosting, production traffic or Ads Gate evidence were changed.


### 10.14 Builder analytics consolidated into River Ways Admin — 2026-12-28

The separate `/builder` page has now been consolidated into the existing River Ways Admin Analytics tab:
- `/builder` redirects to `/riverways-admin?section=operations&tab=analytics`.
- River Ways Admin now persists the selected tab in the URL, so the redirect lands directly on Analytics.
- The Analytics tab retains DAU/WAU/MAU, signups, organizations, module touches and AI events, and now includes the unique Builder metrics: onboarding signals, 30-day cross-business module adoption, and sector-by-module adoption.
- The UI uses the same authenticated River Ways Admin shell. Its server-side RPC gate is the canonical `platform.riverways_admins` roster; customer/business roles, subscriptions and the legacy `public.platform_admins` allowlist do not grant platform access.
- The UI explicitly labels the legacy `total_abandoned` metric as “Not linked to staff (proxy)” and explains it is not a measured abandonment event or cohort-based funnel. This prevents overclaiming from the current underlying query.
- The dashboard presents only aggregate counts/rates and adds an empty/error state if the protected RPC is unavailable or does not authorize the caller.
- The standalone `src/pages/BuilderDashboard.tsx` page and its lazy import were removed. The existing `/builder` route remains as a private redirect for old bookmarks.

Updated frontend regression contract `tests/frontend/lib/builderDashboard.test.ts` now describes the canonical River Ways roster, not the legacy platform-admin allowlist. Domain documentation now places Builder metrics inside River Ways Admin Analytics.

Source commits include ActivityPanels integration `345c0e3`, deep-linking `a7eb121`, route consolidation `2f7e933`, page retirement `8b3342e`, gate test update `556a6d6`, empty-state correction `e117055`, and URL-state correction `cebc888`. This UI integration depends on the final z-ordered migration in 10.13; it remains NOT VERIFIED until CI builds and the clean migration + suites 44/45 pass. No production or staging deployment occurred; Ads Gate remains untouched.
