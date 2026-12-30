# ACCR-001 — Avenize Critical Closure Register

**Register name:** Avenize Critical Closure Register (ACCR)  
**Version/date:** 1.0 — 2026-12-30  
**Repository:** `River-Ways/fabric`  
**Control branch:** `docs/avenize-critical-closure-register-20261230`  
**Integration baseline at creation:** `integration/avenize-master-workstream-20261228` — `1f508d718fe61355616d2d7c7f157d2468865242`  
**Production baseline:** `main` — `ee853666ec98fde08273db0f83dad35f6829b227`  
**Purpose:** One actionable, evidence-backed register of substantial issues that must be closed before Avenize can be certified for Ads and dependable customer operation.

> This register does not declare every historical finding still open. Each item must be reconciled against the current integration head, source, migration state, workflow evidence and safe production read-only evidence before implementation or closure. Historical counts are baselines to re-measure, not assumed current totals.

## 1. Mandate and scope

ACCR-001 is the control point for critical pre-Ads work that is substantial enough to be lost in ad-hoc bug fixing. It covers reliability, security, customer activation, business workflows, data integrity, commercial transactions, public acquisition surfaces, application route coverage, deployment and release evidence.

It does **not** pull forward capabilities explicitly agreed to be post-Ads. Deferred Business Map rebuild, marketplace expansion, MiniMind experimentation, optional Jev integration, advanced research/video capabilities and expanded AI-agent governance remain deferred unless a separate launch-critical dependency is demonstrated and approved.

The existing Avenize Master Workstream Execution Register remains the portfolio-level continuity record. The Operational Readiness Download / Install / Integrate Workfile remains the implementation method and detailed acquisition/adaptation playbook. ACCR-001 is the ordered execution register for critical closure and must be referenced from both.

## 2. Non-negotiable operating rules

1. Preserve all existing PRs and branches. Reconcile and selectively port changes; never blind-merge divergent or oversized branches.
2. Fix root causes, not symptoms. Reuse Avenize's existing modules, tables, RPCs, events, route guards and tests; do not create duplicate subsystems.
3. Every issue records its source, exact location, consequence, dependency, owner, implementation, test and evidence.
4. Status vocabulary: **DISCOVERED → GAP CONFIRMED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → INDEPENDENTLY VALIDATED → CERTIFIED → RELEASED**. **BLOCKED** and **NOT APPLICABLE** require an explanation.
5. Prior-commit passes do not certify a later commit. Required verification must run on the exact current integration SHA.
6. A cancelled, skipped, ignored, queued, stale, unavailable or externally blocked workflow is not a pass.
7. Source-level inspection is not runtime, production or independent evidence.
8. No production customer-data mutation, live charge/refund, secret disclosure/rotation, DNS change, production cutover or irreversible provider action without the appropriate explicit approval.
9. Keep Vercel Free/Hobby. No paid upgrade, quota bypass or paid service without explicit approval. Do not use TinyFish for Avenize engineering or QA.
10. River Ways platform administration is exclusively for authorized River Ways personnel; customer/business roles must never inherit platform-admin access.
11. Use disposable test identities and businesses for writes. Reusable configured E2E accounts remain read-only.
12. Do not weaken security, consent, design, schema, workflow or release gates to obtain green checks.

## 3. Priority definitions

- **P0 — release-critical:** security, tenant integrity, customer activation, core business workflow, payments/entitlements, production data integrity, Ads Gate or release certification.
- **P1 — pre-Ads acceptance:** public acquisition quality, SEO, route completeness, branding, analytics and operational controls required for a credible launch.
- **P2 — important but not a pre-Ads blocker by default:** only promoted to P0/P1 if evidence demonstrates a direct launch dependency.

Priority is about the required order of closure, not permission to forget a lower-priority item.

## 4. Ordered master closure register

| ID | Workstream | Priority | Current evidence / known gap | Required closure |
|---|---|---:|---|---|
| ACCR-01 | Master integration and workflow execution | P0 | Integration PR #1164 remains draft. Current exact head is `226ab317b1177d741c88f7ecf7269cd78fc39b42`; mandatory workflow set has been created but is queued/pending. Earlier runs were cancelled when newer commits arrived. | One stable integration SHA; all required workflows execute and pass on that SHA; no unresolved skipped/cancelled mandatory job; exact logs and artifacts retained. |
| ACCR-02 | Production schema and migration truth | P0 | Canonical live project `kgsgqvatyleetyquffya` has 498 recorded migrations; latest is `20261225210000_refund_integrity`. Repository migration `20261227000100_public_booking_rpc_lockdown.sql` is not in the live ledger. | Reconcile repository migrations, production ledger and live schema read-only; design forward-only changes; prove clean replay and schema parity without unsafe wholesale replay. No live migration until separately authorized. |
| ACCR-03 | Generated contracts and manifests | P0 | Generator drift recurred on earlier exact heads. The generated contract correction for `is_riverways_admin(uuid)` is now present in the current integration line; current exact-head Operationalization rerun remains pending. | Deterministic regeneration; inspect every changed object and security classification; generator no-op check; clean exact-head contract/schema gate. Never hand-edit generated outputs. |
| ACCR-04 | Tenant isolation, RLS, grants and privileged RPCs | P0 | Read-only live inventory: 540 public tables, all with RLS; no public views missing `security_invoker=true`; no SECURITY DEFINER function missing fixed `search_path`. 14 current anon-executable SECURITY DEFINER RPCs match the prior allowlist; expected post-booking-migration surface is 17. Residual anon table grants remain on businesses/services/appointments/user_xp; RLS currently fails closed. | Inventory effective policies/grants/function ACLs; test anonymous, subject-only, inactive, cross-business and privileged callers; preserve positive internal/service-role controls; independently review the 17-RPC surface and revoke unnecessary anon table grants through the reviewed migration. |
| ACCR-27 | Public booking page and anonymous booking contract | P0 | Live `PublicAppointments.tsx` calls `get_public_booking_page`, `get_public_booking_availability` and `book_appointment_by_slug`. Production lacks the two read RPCs and the writer's anon EXECUTE grant. Corrective migration exists in source but is not applied. | Clean-replay and pass database tests #45/#46; independently review the migration's empty search_path, tenant/service/staff checks, slot serialization, client no-overwrite and anon ACL revocations; rehearse rollback; obtain explicit live-migration approval; then validate with disposable business/customer data. |
| ACCR-05 | Staff identity, invitations and onboarding | P0 | Historical live `staff_self_update` permitted role/business reassignment; identity immutability, verified insert contexts, invitation normalization/expiry and SSO provisioning have candidate fixes. Password recovery and onboarding journeys have separate source PRs. Supabase Security Advisor also reports leaked-password protection disabled; the owning Supabase organization is on Free, where native leaked-password protection is unavailable. | Prove signup, email verification, login/logout/refresh, recovery/PKCE, owner/business creation, staff invite/acceptance, expiry/revocation, role assignment and subsidiary creation end-to-end on disposable accounts. Deny self-elevation and tenant reassignment. Verify available password strength/rate-limit/CAPTCHA controls without assuming the Pro-only leaked-password feature. |
| ACCR-06 | Session and account lifecycle | P0 | Recovery and session lifecycle work exists, but current exact-head and real email/browser evidence is incomplete. Native leaked-password protection is disabled and Pro-only on the current Supabase Free organization; no equivalent server-side breach-password control is certified. | Complete fresh signup, verification, recovery, password update, MFA where required, session expiry/refresh, logout and re-login; verify durable membership and no stuck loading or false success states. Record the leaked-password protection limitation as an explicit residual risk until plan eligibility changes or a server-enforced alternative is validated. |
| ACCR-28 | Supabase Auth hardening and password abuse controls | P1 | Supabase Security Advisor observed `auth_leaked_password_protection` WARN on 2026-12-30. Owning organization `htefgnfcokpnhwgjqazc` is on Free; Supabase documentation states native HaveIBeenPwned leaked-password protection is available on Pro and above. Production rate-limit and CAPTCHA settings are not exposed by the connected project metadata and remain unverified. | Verify configured minimum length/complexity, email/SMS rate limits, CAPTCHA/Turnstile and hook settings in Auth dashboard/Management API. Do not upgrade or claim client-only checks as server enforcement. Keep the Pro-only feature as a documented residual risk under the current zero-cost constraint; revisit when paid customers justify the plan. |
| ACCR-07 | Core business workflows and approvals | P0 | OpenWorkspace review exposed the need to prove complete request → approval → execution → record → audit → notification → reporting journeys. PR #1203 contains atomic tenant-scoped approval work but its latest runtime/concurrency evidence was pending. | Test each critical workflow end-to-end; approval must control the action; actor/tenant/role checks must be server-side; prove rollback on denied/failed actions and two-session concurrency. |
| ACCR-08 | Event bus and workflow reliability | P0 | Existing event-bus foundations include durable events, retry worker and dispatch logic; exact retry/replay/idempotency and worker/dispatcher overlap tests have been under active repair. | Prove event persistence, correlation, atomic state transition, idempotency, retry/backoff, dead-letter, operator recovery, replay and concurrent worker/dispatcher safety. No lost or duplicate consequential action. |
| ACCR-09 | Audit trail and notification truth | P0 | Audit/event/notification foundations exist, but complete linkage from committed action to actor, durable event, recipient and report needs proof. | For critical actions, reconcile actor, business, correlation ID, before/after state, durable audit, notification outcome and report. Failed delivery must be visible/retryable and must not falsify action success. |
| ACCR-10 | Pricing catalogue and commercial terms | P0 | Pricing architecture and pricing-constitution checks exist; authoritative catalogue, public price, quote resolver, checkout and subscription benefits must agree. | Trace each plan from public page to server-authoritative quote, currency/minor units, checkout, subscription and terms. Reject client-controlled price/plan manipulation. Verify every displayed benefit exists and is entitlement-backed. |
| ACCR-11 | Provider payments and entitlement settlement | P0 | Atomic Paystack/Paddle settlement exists in candidate work. A confirmed migration-test failure showed legacy `business_entitlements.feature NOT NULL` conflicting with canonical JSONB `features`; selective correction is in #1209. Exact-head runtime verification remains required. | Fresh migration replay; provider signature/raw-body verification; idempotency; amount/currency/customer matching; duplicate/out-of-order/failure/refund/renewal/cancellation tests; reconcile provider, ledger, subscription and JSONB entitlements. Obtain provider-backed transaction evidence under approved test conditions. |
| ACCR-12 | Feature enforcement and dashboard truth | P0 | Entitlement mismatch and dashboard query-error handling were identified. PR #1158 covers fail-closed dashboard semantics; #1207/#1209 cover entitlement schema. | Every paid capability must be enforced server-side; correct plan grants correct feature and seat limits; revoked/expired/failed payment removes access safely. Core dashboard source failures must show an honest error; optional module failures must not fabricate KPIs. |
| ACCR-13 | Revenue attribution and analytics consent | P0 | GA4 marketing property collection was confirmed by the owner, but event quality and revenue attribution were not. Meta CAPI `metaCapi.ts` had no confirmed production caller; consent and GTM/GA4 wiring has source work but browser proof remains incomplete. | Verify reject-all, analytics-only, marketing-only, both-consented, withdrawal and re-consent network behavior; event deduplication; landing → signup → activation → provider-verified purchase attribution. Do not emit Purchase without verified provider/ledger outcome. |
| ACCR-14 | Customer operations and support readiness | P0 | Customer Operations/SLA fixes exist, but ownership, escalation, monitored channels, customer visibility, reopen and resolution feedback need current end-to-end proof. | Verify ticket/request ownership, SLA clocks, escalation, customer updates, internal-only notes, reopen, resolution and accountable support owner. |
| ACCR-15 | Legal, privacy and customer trust | P0 | Public legal copy identifies RIVER WAY'S ENTERPRISE trading as Avenize. Governing law/dispute venue, monitored legal contact and operational privacy evidence remain to be confirmed by qualified review. | Complete legal review; verify data export/deletion/retention, consent withdrawal, incident handling, subscription/cancellation/refund disclosures and monitored contact. Do not represent Avenize as a separate incorporated entity. |
| ACCR-16 | Marketing page purpose and section-count audit | P1 | Source audit now covers 50 URL entries (38 static HTML files and 12 component-driven URLs). All 38 static pages meet the six-section floor; all nine indexable component-driven variants meet the floor. Three conversion/noindex routes (`/signup`, generic `/book`, `/knowledge`) are workflow exceptions, not pages to pad with SEO copy. The resources hub, Odoo alternative guide, Business Operating System guide, Growth Tools and audience-readiness page were expanded. This is source-level evidence only; rendered/browser audit remains blocked because Vercel Preview returned HTTP 402. | Render every indexable URL on the exact Vercel Preview; verify actual DOM section count, content depth and usefulness, H1/H2 hierarchy, metadata, canonical, mobile, accessibility, CTA and claims. Re-audit all 50 URL entries, including expected 404/redirect behavior. Do not mark complete from source counts alone. |
| ACCR-17 | Public sitemap, robots and indexing | P1 | Current SEO candidate `public/sitemap.xml` contains 46 canonical public URLs. Redirecting/non-indexable `/signup`, generic `/book`, `/knowledge` and `/security` are excluded. The AST route test in PR #1224 separately guards against app, platform-admin and token routes entering the public sitemap. Live Vercel/Cloudflare route parity, Search Console submission, recrawl and indexing are not certified. | Verify live canonical public URL inventory against sitemap, robots, redirects, host routing and indexability on exact Preview and Production. Keep authenticated app, River Ways admin and customer-token routes out of the public sitemap. Verify Search Console sitemap submission, canonical selection and indexing after approved deployment. |
| ACCR-18 | Application route sitemap and access map | P0 | Human-readable route/access map updated for draft PR #1224. Candidate router target is 211 definitions: 183 static declarations (44 root-level including `/app`, 138 nested and one index) plus 28 generated legacy aliases; 210 unique non-index path patterns. PR #1224 removes six shadowing aliases, adds one-hop `/dashboard → /app`, and adds an AST TypeScript/JSX generator, route tests, CI check and JSON artifact. These are expected counts pending exact-head CI; route-level component/server authorization remains open. | Pass `npm run avenize:routes:check`, generate and inspect the JSON artifact, reconcile every route with component and server-side authorization, module entitlement, business scope, nav discoverability and loading/empty/error/forbidden states. Run direct URL positive/negative tests for anonymous, member, inactive, wrong-business, wrong-role and unentitled cases. Keep the internal route map separate from public SEO sitemap; never index protected routes. |
| ACCR-19 | Brand v4 and design/UX acceptance | P1 | Brand v4 implementation exists in #1156/#1173 and integrated candidate work. Prior checks passed on earlier heads; latest exact-head responsive, visual and native/device acceptance was incomplete. UI Constitution failure `av-home-category` was previously recorded and requires exact current-head recheck. | Verify wordmark/secondary app mark, forest/parchment tokens, Newsreader/Plus Jakarta Sans/JetBrains Mono, all public/authenticated surfaces, responsive breakpoints, accessibility, Android/iOS builds and device behavior. Re-run Brand/UI Constitution on exact integration SHA. |
| ACCR-20 | Mobile security and native acceptance | P1 | MobSF findings included task-hijacking/tapjacking, cleartext URL and unencrypted-storage checks; candidate hardening exists but current native build/static scan and physical-device acceptance were not certified. | Reconcile Android manifest, task affinity/exported activity, backup/storage and obscured-touch handling; build native package; rerun MobSF and device tests. Record compatibility decision for minimum SDK. |
| ACCR-21 | Vercel hosting, Preview and origin cutover | P0 | Vercel project `fabric` is confirmed as the project carrying `avenize.com` and `app.avenize.com`; `fabric-live` is not the selected target. PR #1224 (draft, based on SEO candidate #1178) makes Vercel Preview the default, adds host-aware marketing/app/payment routing, Vercel security headers, Meta Pixel CSP permission, noindex/cache boundaries, an exact-SHA Production guard and a live Preview probe. The Vercel API returned HTTP 402 because the Free deployment limit exceeded 100 deployments in 24 hours; no Preview was created for the exact SEO candidate SHA. Existing Cloudflare Worker still serves production. | When quota resets, deploy the exact PR candidate to Vercel Preview without upgrading the plan; run `npm run verify:vercel-build` and `VERCEL_PREVIEW_URL=... npm run verify:vercel-preview`; verify marketing root, app shell, payment returns, unknown-route 404s, CSP/Meta Pixel, HSTS, noindex, private app caching and immutable assets. Independently certify header ownership and route parity. Only then consider a separately approved Production promotion and traffic cutover; preserve Cloudflare rollback. No DNS/Worker/Production change before explicit approval. |
| ACCR-22 | CI/CD and ignored/cancelled workflows | P0 | Current exact head `226ab317b1177d741c88f7ecf7269cd78fc39b42` has CI, Schema Drift, Operationalization and security workflows pending/queued. Prior exact-head runs were cancelled by subsequent integration pushes. | Inventory every mandatory workflow and trigger; fix source/runner causes; run on one exact SHA; record run/job IDs and artifacts. Reconcile stale/ignored checks, ensure no cancel-in-progress race, and confirm E2E/build downstream jobs actually execute. Do not treat queued/cancelled workflows as passes. |
| ACCR-23 | Security scan and dependency findings | P0 | Historical Gitleaks history scan reported approximately 150 matches requiring individual classification; no blanket suppression is accepted. Scanner configuration is being made reproducible: Gitleaks pinned to v8.30.1, TruffleHog to v3.101.0, MobSFscan to 1.2.0. Security workflows now preserve a redacted Gitleaks JSON report and TruffleHog metadata-only JSONL artifact (no raw secret field) for classification. The new reports have not yet been produced/inspected; Semgrep, CodeQL, dependency/license and MobSF findings remain separately tracked. | Download and classify every fingerprint by commit/path/rule/context; determine verified vs unverified and whether any credential remains active. Remediate code/config or narrowly document proven false positives. Re-run pinned Gitleaks, TruffleHog, Semgrep, dependency/license review, CodeQL and mobile scans. Rotate only confirmed active exposed credentials under controlled approval; never publish raw scanner output or secret values. |
| ACCR-24 | Cross-module lifecycle and reporting integrity | P0 | Cross-module journey test reported missing CRM/customer/staff/invoice graph edges and authorization failure in a CI fixture; source foundations exist but complete business journeys and report-to-source reconciliation remain unproven. | Validate customer/lead → quote/order → invoice/payment → finance; procurement → inventory; staff → attendance/leave/approval; project → tasks/cost/profit; support → resolution. Verify permissions, persistence, reversals, event links and KPI source totals. |
| ACCR-25 | Data recovery, monitoring and incident operations | P1 | Backup scope/freshness, restore drill, operational alerting and recovery evidence were identified as unverified in the operational-truth audit. | Verify backups and retention; perform an authorized restore drill in isolated environment; test alert delivery, background job failures, provider outage, retry and rollback runbooks with named incident owners. |
| ACCR-26 | Independent release certification | P0 | Independent security/release review and current integrated Preview/payment/production evidence remain outstanding. | Independent reviewer checks exact candidate, security, data integrity, customer journeys, payment, consent, SEO, route map and rollback evidence; record explicit NO-GO/GO decision. Production release remains separately approval-gated. |

## 5. Marketing page audit — detailed acceptance contract

**Authoritative specification:** `docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md`. Do not duplicate or silently diverge from it.

For every public marketing URL:

1. Confirm URL, response status, redirect destination and canonical host.
2. Confirm unique page purpose, target audience, search intent and primary conversion action.
3. Verify at least **six meaningful page-specific sections**; aim for **seven** where useful. Exclude navigation, footer, cookie notice and generic CTA-only strips.
4. Verify each section contributes substantive explanation, proof, use case, process, comparison, objection handling, FAQ or action—not filler.
5. Verify one clear H1 and coherent H2/H3 hierarchy.
6. Verify title, description, canonical, robots, Open Graph/Twitter and applicable structured data.
7. Verify adequate main-content depth, unique copy and factual product/competitor claims.
8. Verify internal links, sitemap inclusion, crawl depth and orphan status.
9. Verify visible CTA, destination, conversion event and consent behavior.
10. Verify mobile rendering, keyboard/accessibility and responsive visual quality.

**Historical baseline to retain, not misrepresent as current:** OpenSEO audit on 2026-12-28 inspected 50 URLs without JavaScript rendering and reported 43 under 150 extracted words and 13 with zero extracted words/H1s. Rendered audit 99a3c6da later rendered 50/50 and reported 61 issues, demonstrating that some raw-crawl warnings were false but thin content and metadata/heading issues remained. The subsequent branch implementation source-checked multiple page families at eight section elements; this does not establish rendered post-change closure.

**Page families:** core conversion; eight feature pages; alternatives hub and seven alternatives; answers hub and answer articles; comparisons hub and seven comparisons; education/resources/growth; four industry variants. The current canonical URL inventory must be recounted before declaring the target page count.

## 6. Public sitemap versus application route map

These are separate deliverables with separate security boundaries.

### 6.1 Public marketing sitemap

- Only canonical, public, indexable marketing/resource pages.
- Exclude redirects, private help content, signup destinations that redirect to the app, authenticated `/app/*`, customer portals requiring tokens, and River Ways platform administration.
- Reconcile `sitemap.xml`, `robots.txt`, host routing, redirects, canonical tags and live rendered URLs.
- Confirm Search Console sitemap submission and recrawl after a verified deployment.

### 6.2 Internal application route/access map

The historical count of 139 routes (74 module-gated, 53 member-guarded, 12 redirects) is a starting point only. Recount the current route tree from `src/App.tsx`, nested route components, lazy modules, `RequireModule`, membership/role guards, navigation definitions and server-side authorization.

Required route-map fields:

| Field | Meaning |
|---|---|
| Route ID / path | Stable route identity and URL pattern |
| Page / purpose | What the page does for the business |
| Module owner | The Avenize module responsible for it |
| Access class | Public, authenticated, member-guarded, module-gated, platform-admin or redirect |
| Role / membership rule | Exact permitted business role and active membership condition |
| Entitlement | Required plan/capability, if applicable |
| Data boundary | Business/tenant scope and server-side enforcement |
| Navigation | Where it is discoverable; distinguish hidden route from inaccessible route |
| States | Loading, empty, error, forbidden, missing module and not-found behavior |
| Test evidence | Direct URL positive/negative tests and server/RPC authorization evidence |

Acceptance: every route is classified; no orphaned/duplicate/unsafe route; redirects are valid and loop-free; client navigation and direct URL behavior agree; server-side authorization protects data; platform-admin routes are restricted to River Ways personnel. This map is internal and is **not** a public sitemap.

## 7. Ordered execution waves

### Wave 0 — establish a truthful current baseline
1. Refresh exact integration and production baselines; inspect open PRs and branch ancestry.
2. Inventory required workflows and current run states; do not trigger redundant runs while queues are saturated.
3. Reconcile source, migration ledger, generated manifests and known production drift using read-only inspection.
4. Confirm which historical findings are already fixed, still open, externally blocked or superseded.
5. Assign each confirmed issue an owner and next executable action.

### Wave 1 — close security and data-integrity foundations
ACCR-02, ACCR-03, ACCR-04, ACCR-05, ACCR-06, ACCR-22, ACCR-23.

### Wave 2 — close core business operations and commercial truth
ACCR-07, ACCR-08, ACCR-09, ACCR-10, ACCR-11, ACCR-12, ACCR-14, ACCR-24.

### Wave 3 — close acquisition, application map and customer trust
ACCR-15, ACCR-16, ACCR-17, ACCR-18, ACCR-19, ACCR-20, ACCR-13.

### Wave 4 — close deployment and certify Ads readiness
ACCR-21, complete remaining Ads Gate evidence, then ACCR-26. ACCR-25 must be closed to the agreed launch-risk threshold before release approval.

## 8. First active queue — start here, do not randomize

| Sequence | Item | First action | Stop condition |
|---:|---|---|---|
| 1 | ACCR-01 / ACCR-22 | Let the latest exact-head integration workflow set finish; do not push another integration commit while required checks are running. | One current SHA and trustworthy run inventory exist, with no mandatory job cancelled or skipped. |
| 2 | ACCR-02 / ACCR-03 | Reconcile current migration chain, production ledger snapshot and generated manifest outputs. | Every mismatch is classified; clean migration replay and generator no-op checks pass. |
| 3 | ACCR-04 | Review effective RLS, grants and the authenticated SECURITY DEFINER risk surface; run negative/positive tenant tests. | No unresolved known tenant/privilege bypass in the candidate; exact-head proof exists. |
| 4 | ACCR-27 | Validate public booking migration #20261227000100 on the complete clean chain using tests #45/#46; independently review its security and transaction invariants. | Clean replay and tests pass; rollback rehearsal is documented; explicit live-migration approval is obtained before any production application. |
| 5 | ACCR-11 / ACCR-10 / ACCR-12 | Verify selective #1209 entitlement correction and atomic settlement integration; inspect payment/plan path end-to-end. | Fresh migration and runtime settlement matrix pass. |
| 6 | ACCR-07 / ACCR-08 / ACCR-09 | Inspect existing approvals/event bus and tests; identify the next unverified transaction boundary. | Workflow, retry/replay and audit behavior pass focused tests. |
| 7 | ACCR-18 | Generate a current route inventory from the actual route tree and access guards. | Every route has owner, access class and evidence target. |
| 8 | ACCR-16 / ACCR-17 | Reconcile 50-URL architecture, current static page set, rendered audit and live sitemap. | Every page meets section/content contract and public indexability is correct. |
| 9 | ACCR-13 / ACCR-14 / ACCR-15 | Verify consent/attribution, support ownership and legal operating gaps. | Realistic end-to-end evidence and qualified legal review are recorded. |
| 10 | ACCR-19 / ACCR-20 / ACCR-21 | Exact-head brand/native/browser QA and isolated Vercel Preview when quota allows. | Responsive/native and host-parity evidence passes. |
| 11 | ACCR-26 | Independent review of the integrated candidate and explicit release decision. | Every mandatory pre-Ads gate has evidence; no unresolved P0. |

## 9. Evidence record required for every item

- **ACCR ID / title:**
- **Discovery date and source:**
- **Symptom and customer/business impact:**
- **Root cause:** CONFIRMED / HYPOTHESIS / UNKNOWN
- **Source location:** file, function, table, policy, RPC, route, workflow
- **Current integration base SHA / candidate SHA:**
- **Related PRs and source branches:**
- **Owner:**
- **Dependencies / blockers:**
- **Implementation commit(s):**
- **Focused test command and raw result:**
- **Exact GitHub Actions run/job IDs:**
- **Migration replay / generated-artifact evidence:**
- **Browser, Preview, device or production read-only evidence:**
- **Independent reviewer:**
- **Remaining risk / rollback:**
- **Status and closure decision:**

## 10. Current known constraints

- Vercel Free/Hobby daily deployment-rate limit was previously exceeded. Wait for quota reset and make Preview attempts selective; no paid upgrade.
- Cloudflare Managed Challenge returned HTTP 403 to live origin/header probes. This is an external verification blocker, not a pass and not automatically an application defect.
- No production release, DNS cutover, production migration, real payment, customer-data mutation or secret operation is authorized by this register.
- Do not use older READY Preview, old branch CI or source-only tests as evidence for the latest candidate.

## 11. Register maintenance

This file is the active issue-level control register. Update the existing row as work progresses; do not create duplicate entries for the same root cause. Add a new row only when a distinct defect or acceptance obligation is discovered. Every update records the exact SHA and evidence. The portfolio master register and Operational Readiness Workfile must link back to this file.

**Initial decision:** Production / Ads release remains **NO-GO** until the required P0/P1 closure evidence and independent certification are complete.


---

## 2026-12-30 08:10 UTC — exact-head workflow and route-inventory baseline

**Current integration candidate:** PR #1164, head `a1515e959dcb54e4d7258c7110ff831b89c7e49a`.  
**Register PR:** #1210, documentation branch.  
**Application route source:** `src/App.tsx`, blob `26279ea4144d386c3379478e7fc5c11f48899354`.

### Exact-head workflow evidence

The following Actions runs were observed for integration head `a1515e9`:

| Workflow / run | Result at inspection | Interpretation |
|---|---|---|
| CI #52707712850 | Running/queued; Session Lifecycle, Schema Drift, Python Security/Manifest, Design Constitution, Lint and UI/UX Constitution passed; UX Gate, Unit Tests and UI Contract were still running; remaining jobs queued | Partial pass only; not full CI |
| Schema Drift #52707712845 | migration-test, schema-drift, pricing-constitution and shadowed-columns passed; design-constitution, contract-manifest and dead-ui queued | Partial pass only |
| Chain Verification #52707712985 | PASS | Exact-head chain check |
| Operationalization #52707712781 | PASS | Exact-head operationalization check |
| Brand Constitution #52707712820 | PASS | Exact-head brand check |
| Launch Performance #52707713110 | PASS | Exact-head performance check |
| Store Readiness #52707713176 | PASS | Exact-head store-readiness check |
| Capability Foundation #52707712912 | PASS | Exact-head capability check |
| Agent Harness #52707712884 | PASS | Exact-head agent-harness check |
| Dependency Review #52707713111 | PASS | Exact-head dependency review |
| CodeQL #52707713221 | PASS | Exact-head CodeQL |
| Launch Security #52707713192 | FAIL (exit 2) | 20-point audit remains WARN on effective RLS/grants, route/RPC authorization proof, record-level tenant isolation, mass-assignment, native Auth throttling, mandatory bot protection and strict per-route input validation. No current-tree secret pattern was reported; the failure is not evidence of a confirmed exploit. |
| Free Adversarial Security Battery #52707712817 | FAIL (exit 2) | Semgrep itself reported 0 findings across 1,571 files / 412 rules. Deterministic security audit returned WARN/exit 2; ZAP and Nuclei jobs were skipped, not passed. |
| ASAL-5 #52707713239 | FAIL / externally blocked | Production probes of `avenize.com`, `avenize.com/security` and `app.avenize.com/app` returned Cloudflare Managed Challenge HTTP 403; origin headers could not be inspected. |
| Acquisition Readiness #52707713141 | In progress | Do not infer result |
| UX Tests #52707713080 | In progress | Do not infer result |
| Mobile Native Build #52707713042 | Cancelled | Not a pass; requires a controlled current-head rerun |

**Immediate interpretation:** the candidate has useful exact-head green checks, but it is not release-certified. The static security warnings are actionable proof gaps; ASAL-5 is externally blocked by the current Cloudflare challenge. Keep those distinct.

### Application route source audit

- Current integration `src/App.tsx` blob: `26279ea4144d386c3379478e7fc5c11f48899354`.
- Source inventory: 43 root-level route declarations (including the `/app` parent), 138 nested `/app` child declarations, one index route and 34 generated legacy aliases — 216 route definitions represented.
- The historical 139-route count is stale relative to this source snapshot. The 215 count includes aliases and route definitions and must not be presented as 215 unique destinations.
- Detailed initial path inventory and access-class caveats are in `docs/operations/AVENIZE_APPLICATION_ROUTE_ACCESS_MAP_2026-12-30.md`.
- Confirmed source discrepancy: master integration still declares generic `/book` as `PublicAppointments`; SEO PR #1178 intends generic `/book` to redirect to `/contact` and keep only `/book/:slug` as business-specific booking. Selectively reconcile and test; do not assume PR #1178 is integrated.
- Important guard distinction: App.tsx `guarded()` is an error boundary, not an auth guard. Nested `/app/*` routes inherit parent `RequireAuth`; `mg(module)` adds `RequireModule`; top-level component and token routes require separate inspection.

### Next actions from this evidence

1. Inspect Launch Security audit output and classify each WARN as source gap, missing live configuration or evidence gap. Do not convert warnings to passes by changing thresholds.
2. Obtain a permitted origin inspection path or Cloudflare configuration evidence for ASAL-5; do not weaken Managed Challenge.
3. Let the current CI, Schema Drift, UX and Acquisition runs finish before triggering redundant suites.
4. Build the AST-backed application route/access map from App.tsx and nested components; then execute the direct-URL and server authorization matrix.
5. Reconcile generic `/book` behavior from PR #1178 into the integration candidate after source comparison and targeted tests.
6. Recount and rendered-audit every public marketing URL against the authoritative 50-URL architecture and six-section minimum/seven preferred requirement.

No production migration, customer data, payment, secrets, DNS, Cloudflare Worker or production deployment was changed. Production / Ads remains NO-GO.


---

## 2026-12-30 08:35 UTC — execution update / first source audits

**Current master integration candidate:** PR #1164, head `d4673bf82b4513833f33d0bd1fa4debdf6476537`.  
**Active control register PR:** #1210.  
**Related focused implementation PRs:** #1211 (marketing sitemap/indexability) and #1212 (platform-admin roster authority). Both remain draft; no production changes have been made.

### Current exact-head workflow evidence — integration `d4673bf`

| Run | Result | Finding |
|---|---|---|
| CI #52709049676 | In progress at last poll | Type Check, Unit Tests, Localization, UI/UX Constitution, Lint, Schema Drift Check, Agent Harness, Session Lifecycle, Design Constitution, Python Security/Manifest, Anti-Slop, UI Contract and Edge Functions Type Check passed; Migrations Apply Clean and UX Gate were still running. |
| Schema Drift #52709049764 | FAIL | `schema-drift`, `dead-ui`, `design-constitution`, `pricing-constitution`, `shadowed-columns`, `contract-manifest` and `governance` passed. `migration-test` failed at Service-only RPC JWT-role guards because active River Ways roster user was not recognized by `is_platform_admin()`. |
| Launch Security #52709049674 | FAIL | The 20-point audit remains WARN on effective RLS/grants, route/RPC authorization proof, record-level tenant isolation, mass-assignment, native Supabase Auth throttling, mandatory bot protection and strict per-route input validation. Exit 2 is a release blocker. |
| Free Adversarial Security Battery #52709049751 | FAIL | Semgrep reported 0 findings across 1,571 files / 412 rules. The deterministic Avenize security audit returned WARN/exit 2; ZAP and Nuclei jobs were skipped, not passed. |
| ASAL-5 #52709049686 | FAIL / externally blocked | Cloudflare Managed Challenge returned HTTP 403 for `avenize.com`, `avenize.com/security` and `app.avenize.com/app`; origin security headers could not be inspected. |
| Mobile Native Build #52709049724 | PASS | Exact-head native build gate passed. |
| Brand Constitution #52709049759 | PASS | Exact-head brand gate passed. |
| Launch Performance #52709049793 | PASS | Exact-head performance gate passed. |
| Store Readiness #52709049871 | PASS | Exact-head store readiness passed. |
| Capability Foundation #52709049819 | PASS | Exact-head capability foundation passed. |
| Operationalization #52709049943 | PASS | Exact-head operationalization passed. |
| Agent Harness #52709049816 | PASS | Exact-head agent harness passed. |
| Standalone Feature Completeness #52709049723 | PASS | Exact-head feature completeness passed. |
| Dependency Review #52709049739 | PASS | Exact-head dependency review passed. |
| CodeQL #52709049956 | PASS | Exact-head CodeQL passed. |
| Chain Verification #52709049741 | PASS | Exact-head chain verification passed. |
| UX Tests #52709049778 | PASS | Exact-head UX tests passed. |
| Acquisition Readiness #52709049749 | In progress at last poll | No conclusion claimed. |
| Free Security Certification #52709049693 | In progress at last poll | No conclusion claimed. |

### P0 authorization correction in progress — ACCR-04

The migration-test failure is a real contract mismatch, not a test to weaken: the test requires `is_platform_admin()` to resolve exclusively through active `platform.riverways_admins(user_id, active)`, while the existing implementation still checked the legacy `public.platform_admins` email allowlist. PR #1212 adds a forward-only function migration, fails closed for anonymous/subject-only/inactive/missing-roster contexts, explicitly denies legacy email-only access, and updates related contract comments. It is **implemented in draft PR #1212, not yet verified or integrated**. The external production roster's authorized membership must be checked before release; this migration does not provision or mutate production roster rows.

### Marketing section-count audit — ACCR-16

A source-level page-by-page audit now exists at `docs/seo/AVENIZE_MARKETING_SECTION_COUNT_AUDIT_2026-12-30.md`, against SEO PR #1178 head `91d945d228d44f449914d0bdebb7790ed1f79014` and the authoritative 50-URL architecture.

- All 50 URL entries are accounted for: 38 static HTML artifacts and 12 component-driven URL entries.
- Corrected section counting uses the H1 hero plus every top-level H2 block; the first pass incorrectly counted only the first H2 inside each `<section>` wrapper. Of the 38 static files, **36 meet** the six-section structural minimum and **2 fail**: `/resources` (H1+H2 score 4) and `/resources/odoo-alternative-african-smes` (score 5).
- The `/growth` React page has only 4 meaningful section regions and also fails. Thus **3 public content pages** are below the structural minimum.
- `/answers/who-is-avenize-for` (score 7), `/pricing` (score 7) and `/resources/business-operating-system` (score 6) meet the structural minimum, but still need page-specific content/claims review. The legacy `/security` artifact scores 6 structurally; its remaining issue is inconsistent origin routing, not section count.
- The four industry variants use a 7-section component; Privacy (11), Terms (16), Contact (6) and Cookies (7) pass source-level counts. Help Center is noindex; signup and generic booking are conversion/redirect flows and need workflow/browser checks rather than SEO paragraph padding.
- These are source-level counts only. Meaningfulness, rendered DOM, mobile layout and CTA behavior still need browser verification.

### Marketing sitemap and indexability — ACCR-17

PR #1211 selectively implements the public boundary correction: generic `/book` redirects to `/contact`; `/book/:slug` remains; generic `/book` and unverified `/knowledge` are removed from the public RouteMeta allowlist; Vercel Preview hosts become noindex; `/signup`, `/book`, `/knowledge` and `/security` are removed from the marketing sitemap. Source count is now 46 (from 50). Read-back/source assertions passed. PR #1211 CI and Schema Drift were still running/queued at last poll; no test or rendered verification is claimed.

**Additional delivery-path discrepancy:** SEO PR #1178's Vercel config redirects `/security` to `/answers/avenize-security`, but its Cloudflare Worker still lists `/security` in `STATIC_MARKETING_PAGES` and the legacy artifact contains only two sections. Until the Worker is removed from the delivery path or updated to the same redirect, the sitemap change alone does not guarantee canonical behavior on all origins. Add this to ACCR-21/17 closure.

### Application route/access map — ACCR-18

Initial source map: `docs/operations/AVENIZE_APPLICATION_ROUTE_ACCESS_MAP_2026-12-30.md`. It records 216 route definitions in current App.tsx source: 43 root-level declarations (including the `/app` parent), 138 nested children, one index route and 34 generated legacy aliases. This is not 216 unique destinations. The older 139-route snapshot is stale. The map correctly distinguishes `guarded()` error-boundary wrapping from actual authorization; every nested `/app/*` child inherits `RequireAuth`, and `mg(module)` adds `RequireModule`. Component-level role checks, data/RPC authorization, direct URL tests and the AST-backed complete inventory remain open.

### Updated next actions

1. Verify PR #1212 migration and regression tests on its exact head; resolve the platform-roster authority mismatch without weakening the test.
2. Close every Launch Security WARN with effective schema/grant evidence or an actual remediation; do not lower thresholds.
3. Resolve ASAL-5 by obtaining an authorized origin/header inspection path or provider-side evidence; do not weaken Managed Challenge.
4. Fix the seven marketing content failures and reconcile the stale `/security` Worker route with Vercel behavior.
5. Run the rendered 50-URL audit and complete the route-by-route authorization matrix on an exact integrated Preview.
6. Re-poll the in-progress CI, Acquisition Readiness and Free Security Certification runs; record final job-level evidence.

**No production database, roster, customer data, payment, secret, DNS, Worker deployment or production release was changed. Production / Ads remains NO-GO.**


## 2026-12-30 08:55 UTC — platform authority reconciliation update

### ACCR-04 / ACCR-22 — one canonical platform-admin authority

PR #1212 now reconciles both competing test contracts. The first implementation changed `is_platform_admin()` to the active `platform.riverways_admins` roster, which passed the active-roster test but exposed a second RLS-suite expectation: `is_riverways_admin()` still authorized through the legacy `public.riverways_admins` email table and the RLS suite expected both admin gates to agree.

The corrected implementation makes the active `platform.riverways_admins(user_id, active)` roster the sole authority for **both** `is_platform_admin()` and `is_riverways_admin()`. The legacy `public.platform_admins` and `public.riverways_admins` email allowlists no longer grant access independently. Regression tests now cover:

- active roster member is accepted by both gates;
- inactive roster member is denied by both gates;
- anonymous and subject-only JWTs are denied by both gates;
- a legacy-only email allowlist entry is denied by both gates;
- an ordinary customer/business owner in the legacy platform allowlist is denied;
- browser roles cannot read the external platform roster table directly;
- anonymous role cannot execute either admin helper.

The migration fails closed when the external roster schema/table is unavailable and does not provision or modify any production roster rows. The production roster must be checked for the currently authorized River Ways personnel before any release.

### Generated contract artifacts

The Schema Drift generator ran on PR #1212 head `12db812f87aced0806e22b25ee8d8e2c71538476` and uploaded artifact `generated-contract-artifacts` (artifact ID `18224374441`). Its exact diff identified both admin function definitions moving to `20261230110000_platform_admin_active_roster_authority.sql` in `supabase/contract/production_contract.json` and `supabase/constitution/rpc-manifest.json`. Those generated metadata changes have been committed to PR #1212; no other generated constitution manifests were changed by that run.

### Verification state

- Prior PR #1212 run #52711409420 failed the RLS attack suite because the second admin gate still used the legacy email allowlist; contract-manifest also detected stale generated metadata. This is the evidence that triggered the unified-gate correction.
- Current PR #1212 head: `239a0ec8caa5503e6042ad73cae4677f60b6c603`. Fresh Schema Drift run #52715491603 and CI run #52715491700 were queued at last poll; Brand Constitution and Cloudflare PR Preview passed; Launch Performance was in progress. No final pass is claimed yet.
- PR #1211 remains blocked by the same inherited integration-base migration-test failure until the canonical admin fix is integrated and revalidated. Its own route/sitemap checks still require exact-head CI and rendered verification.

**Next action:** wait for the current #1212 Schema Drift and CI runs. If migration-test and contract-manifest pass, reconcile #1212 into the integration candidate, then rerun the full exact-head integration suite before updating #1211's base and certifying its route/sitemap changes.


## 2026-12-30 09:25 UTC — marketing section floor closed at source level

PR #1178 SEO branch now has a complete content pass for the three pages that were below the section minimum, plus the audience-readiness and Business Operating System guide refinements:

- `/resources`: 6 section wrappers, H1+H2 score 7, 409 words.
- `/resources/odoo-alternative-african-smes`: 7 section wrappers, H1+H2 score 8, 559 words. Vendor-specific claims remain date-qualified and Avenize feature parity is explicitly not implied.
- `/growth`: 7 section wrappers; adds a growth experiment, market questions and calculator assumptions/privacy/limitations.
- `/answers/who-is-avenize-for`: readiness section added; 5 section wrappers, H1+H2 score 8.
- `/resources/business-operating-system`: expanded and split into 7 semantic sections, 456 words.

The corrected source audit now records **38/38 static HTML pages meeting the six-section structural minimum**, with all indexable component-driven marketing pages also meeting the minimum. The three conversion/noindex routes (`/signup`, generic `/book`, `/knowledge`) remain workflow/noindex exceptions, not content pages to pad with SEO copy. The old `/security` artifact is structurally adequate but remains a route-parity issue until PR #1211's Worker/Vercel redirects are verified.

The structural rule is now automated in `scripts/verify_discovery_contract.py`, invoked by the Launch Performance workflow through `npm run avenize:discovery:check`: static indexable pages require exactly one H1 and at least six H1+H2 content blocks; the marketing homepage and public marketing React components require at least six section regions and one H1. H3s are not counted as top-level sections.

**Current SEO candidate head:** `145a155f415bdc04fd5ccb32b55a599fa267799e`. Exact-head workflow runs have been triggered; at last poll no runs had yet been returned for this final head. Source-level completion is not rendered/browser certification. Remaining SEO acceptance includes rendered 50-URL validation, content-claim review, mobile/CTA review, Search Console indexing and live Vercel/Cloudflare route parity.


## 2026-12-30 11:10 UTC — Customer One operational freeze and production probes

**Critical path supersession:** the immediate release target is now one Customer One journey, not full Avenize or Ads Gate completion. Ads remain paused until lead capture is verified in the Ops Console.

### Frozen Customer One path
Sign up → create business → owner invites one manager → manager receives the shareable invite link, accepts and signs in → creates contact → creates deal linked to that contact → raises invoice linked to that deal. Payment collection is excluded unless Customer One confirms it is required on day one.

The base `staff` role is view-only for CRM/invoice actions in the current RBAC matrix. The least-privilege role that can create contacts, deals and invoices is `manager`; owner/admin issues the manager invite. People currently generates and copies an invitation URL for manual sharing; it does not send invitation email itself.

### Production probes — read-only, project `kgsgqvatyleetyquffya`
- `get_current_staff()` and the current AuthContext dependency `get_current_membership()` both exist and grant EXECUTE to `authenticated`; their definitions are scoped to `auth.uid()`. The old August staff lookup permission failure was not reproduced.
- Historical missing edge functions are stale: 39 functions are deployed, and all 12 names in the historical deployment plan are present. Runtime health/source parity still needs path-specific verification.
- Auth rate-limit RPCs exist and are intentionally service-role-only under the later lockdown migration. `authSecurity.ts` has no repository callers; Login, Signup and ForgotPassword do not wire it. The intended protection is native Supabase Auth throttling until a trusted server-side IP-aware limiter exists. Verify live Auth limits; do not grant privileged RPCs to browsers.
- The broad `staff_self_update` policy and column grants allow all columns on the user's own row. Identity trigger blocks `id`, `business_id`, and `user_id` reassignment, but the role trigger allows any owner/admin caller to change roles and does not prevent an admin assigning themselves `owner`. Direct `active_role='owner'` updates also bypass the `set_active_role()` held-role check.
- Contacts/deals policies are tenant-only; `create_invoice` checks active membership but not role. The invoice RPC is SECURITY DEFINER, so invoice-item RLS alone does not stop base staff from creating invoices.
- CRM currently did not populate the existing `deals.contact_id` FK. The `invoices.deal_id` FK exists, but `create_invoice` has no `p_deal_id` input. Therefore contact → deal → invoice relationship integrity is incomplete.
- Security Advisor still reports leaked-password protection disabled and broad SECURITY DEFINER warnings. The repository's master checklist records an application-layer HIBP k-anonymity compensating control; verify the actual signup/password-setting/reset paths before certification.

No production writes, migrations, function deployments, permission changes, payment actions, secrets, DNS or hosting changes were performed.

### Work branches and evidence
- Freeze and `LATER.md`: draft PR #1213, head `27caf2434615ebf4965cf611c074a93dd71f61b9`.
- Regression probes: draft PR #1214, head `fbac51f1d95ba10557ee7c6764c75f907bcae295`. Tests target admin→owner self-promotion, direct active-role bypass, base-staff CRM/invoice writes, cross-tenant contact linking, and manager positive controls.
- CRM frontend correction: draft PR #1216, head `cbcfa9c96302c64eba715129c348bf23a9236575`. Deal creation now selects an existing same-business contact and writes `contact_id`; contact email is optional. Exact-head CI is queued, not yet passed.
- Backend branch `fix/customer-one-backend-20261230` exists but has no code commit yet. The required migration work is not certified or deployed.
- Three isolated backend/frontend/test branches were created from the same baseline. ChatGPT cannot launch external Claude Code sessions; no such sessions are claimed to be running.
- Vercel Preview checks are blocked by the Hobby build-rate limit. Keep the Free/Hobby plan; do not upgrade.

### Ordered next work
1. Backend: prevent admin→owner self-promotion; require active-role changes through validated RPC; align contacts/deals/invoice RLS and RPC role checks with the RBAC matrix; enforce same-business contact/deal references; extend invoice creation to persist a validated `deal_id`.
2. Tester: run the regression SQL suite on a disposable migrated database; prove base staff denied and manager allowed; prove two-business isolation and role boundaries.
3. Frontend: finish the contact-linked deal flow, invoice deal selector, loading/error states and visible role-correct controls.
4. Integrate one branch at a time; exact-head typecheck, build, migration tests, RLS attack suite and E2E must pass before merge.
5. Only after user approval and a verified recoverable production backup: perform the production fresh-account walkthrough twice, then the human phone walkthrough. No production migration or deploy without approval.
6. Ads remain paused until lead capture reaches the Ops Console.

**Status:** freeze DOCUMENTED; production probe PARTIALLY COMPLETE; CRM contact→deal frontend fix IMPLEMENTED ON BRANCH; backend authorization/relationship fixes NOT IMPLEMENTED; regression tests ADDED, CI QUEUED; production journey NOT RUN; certification NO-GO.


## 2026-12-30 12:35 WAT — rendered SEO coverage and CodeQL correction

### ACCR-16 / ACCR-17 — rendered acceptance coverage strengthened

On SEO candidate PR #1178, expanded `scripts/marketing-smoke.mjs` so the rendered browser test now covers:

- **36 static SEO pages**, including the previously omitted `/pricing` page (the other 35 resource, alternative, comparison, feature and answer pages remain covered).
- **9 public component page variants**: Growth Tools; all four industry variants (professional services, construction, retail and education); Privacy; Terms; Contact; and Cookies.
- Exactly one rendered H1 on every checked static/component page.
- At least six rendered H1+H2 blocks for each static page, and at least six actual `main section` regions for each component page.
- Existing title, description, canonical, visible-word, font-loading, homepage CTA/navigation and browser-error checks remain in place.

This is a stronger automated browser contract, but it is not yet a pass: the current-head Launch Performance run is still queued and has not produced a browser result. The generic `/book`, `/signup`, `/knowledge` and legacy `/security` route behaviors remain separate redirect/noindex/flow checks, not SEO content pages.

### ACCR-23 — CodeQL finding corrected at source

- Fixed the duplicated escape in the multiline SQL assertion in `tests/frontend/lib/inviteFlow.test.ts`: the regex now uses the correct JavaScript whitespace classes `[\\s\\S]` rather than a repeated-backslash character class.
- This is a source correction, not a CodeQL closure claim. Fresh CodeQL must run on the latest SHA and show the finding gone.
- The earlier Scorecard pinned-dependency comment against `.github/workflows/operationalization.yml` is stale relative to the inspected current workflow file: its checkout, setup-node and upload-artifact actions are pinned to full commit SHAs. Recheck the latest Scorecard report before changing any workflow pin; do not make a speculative edit.

### Current exact candidate and verification

- SEO PR #1178 head after these changes: `6df407d352aac17220120cacd23eb663abe8a247`.
- Fresh Actions run set exists for this head. At the 12:35 WAT poll, required runs were queued or pending; none is counted as passed or failed until job conclusions and logs are available.
- No exact-head Vercel Preview confirmation has yet been observed for this SHA. A prior Preview for an earlier commit is not sufficient.
- CI's Launch Performance workflow builds without real Supabase variables. This must remain isolated from deploy certification: do not inject production credentials into CI. Vercel's own deployment preflight still requires the dedicated Preview Supabase URL/key and Preview/Production project-ref separation. If Launch Performance is to exercise an app bundle, use an explicitly synthetic non-production test configuration and never reuse it in a deployable artifact.

**Status:** content source fixes implemented; expanded rendered test implemented; CodeQL source correction implemented; exact-head browser, CI, security and Preview evidence pending. No production deployment, database write, payment, DNS change, secret disclosure/rotation or release occurred.


## 2026-12-30 12:40 WAT — CI browser-build environment made explicit

### ACCR-21 / ACCR-22 — remove misleading placeholder Supabase bundle from CI-only builds

- The main CI `Build` job and `Avenize Launch Performance` browser-smoke job previously ran `npm run build` without `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`. Because `src/lib/supabase.ts` has a local fail-visible fallback, those test bundles could embed `placeholder.supabase.co` and the browser smoke could emit a missing-config console error even though it was testing public routes.
- Both CI-only jobs now receive the same deliberately non-production sentinels already used by the UX suite: `https://example.supabase.co` and `ci-test-key`. No production or staging secret is passed to CI. These values are intentionally rejected by the Vercel required deploy preflight, so they cannot be reused as a deployable Preview configuration.
- Added a deployment-contract regression test asserting the two CI jobs use these sentinels and that Vercel retains its required preflight and publishable-key validation.
- This removes a false environmental failure from browser testing; it does **not** prove a real app connection. Vercel Preview still needs its dedicated non-production Supabase URL/key and a distinct Preview project ref from Production.

### Current candidate / Actions state

- Latest SEO PR #1178 head: `b336b19c7c82e9ec61c8d4df0835145c5e109f03`.
- Fresh CI, Launch Performance, CodeQL, Launch Security, Schema Drift, Operationalization and other required workflow runs are attached to this SHA, but at the 12:40 WAT poll the runs were queued/pending and had not yet produced job-level results. No pass is claimed.
- Vercel's deployment lookup for this exact SHA returned **no deployment** in the selected `fabric` project. The last READY Preview is for an older SHA and is not acceptance evidence. Do not trigger repeated deploy attempts while the Free/Hobby daily quota is constrained.
- Cloudflare PR-preview bot reports the Worker previews as **Skipped / Not deployed**; this is expected to be distinct from the Vercel Preview path and is not Vercel evidence.

**Status:** CI environment source fix implemented; regression test implemented; all exact-head verification remains pending. No production credentials, deploys, DNS, data, payment or customer state changed.


## 2026-12-30 12:50 WAT — hosted runner allocation failure confirmed; quota attribution corrected

### ACCR-22 — exact no-runner evidence

For SEO candidate commit `b336b19c7c82e9ec61c8d4df0835145c5e109f03`, these independent mandatory workflows were created and then cancelled before any step executed:

| Workflow | Run ID | Job ID(s) | Observed state |
|---|---:|---|---|
| CI | 52742499823 | 163238981832, 163238981973, 163238982019, 163238982086, 163238982157, 163238982162, 163238982174, 163238982181, 163238982269, 163238982355, 163238982359, 163238982373, 163238982432, 163238982577, 163238982766 | cancelled; runner_id 0; zero steps |
| Launch Performance | 52742499881 | 163238977304 | cancelled; runner_id 0; zero steps |
| CodeQL | 52742499744 | 163238976568 | cancelled; runner_id 0; zero steps |
| Launch Security | 52742499768 | 163238976810 | cancelled; runner_id 0; zero steps |
| Schema Drift | 52742499624 | 163238978327, 163238978628, 163238978726, 163238978775, 163238978792, 163238978815, 163238978829, 163238978942 | cancelled; runner_id 0; zero steps |
| Operationalization | 52742499686 | 163238976728 | cancelled; runner_id 0; zero steps |

Job-log retrieval for CI Lint, Launch Performance and CodeQL returned `BlobNotFound`. This confirms no runner log was produced; it is not evidence that tests executed and failed.

A targeted rerun of Launch Performance created attempt 2, run `52742499881`, job `163241112882`; it again ended cancelled with `runner_id=0` and zero steps. This rules out a one-off stale first attempt but does not identify the root cause.

### Important correction to historical diagnosis

- The 2026-10-08 outage report accurately records a **historical** private-repository quota exhaustion at that time.
- The repository API now reports `private=false`. GitHub's current documentation says standard GitHub-hosted runners are free for public repositories; therefore the old 2,000-minute private-repo quota must not be used as the automatic explanation for today's failures. The guard script and CI comments have been corrected: the 60 runner-minute/day estimate is an internal scheduled-workload/concurrency budget, not a billing quota.
- GitHub Status showed no declared incident for 30 December at the time checked. This does not rule out a repo/account-specific restriction or hosted-runner provisioning fault.
- Current root cause is **UNRESOLVED — hosted runner not allocated before job execution**. The available repository-scoped token cannot inspect Actions permissions, billing or check-run annotations. Do not pay to upgrade, change repository visibility, or alter workflow runner labels on this evidence alone.

### Required next verification

1. Inspect run Summary annotations for the exact runner-allocation message.
2. Owner checks repository and account Settings → Actions (allowed actions, approval requirements and account restrictions) and billing/usage only as a diagnostic; public standard runners do not incur minutes.
3. Run the existing manual-only `.github/workflows/runner-probe.yml` (single `ubuntu-latest` job, no `uses`, no secrets) after settings are checked. If it also has `runner_id=0`, escalate the run/job IDs and UTC timestamps to GitHub Support.
4. Once one runner is actually allocated, rerun the exact latest candidate workflows. Do not treat cancelled/zero-step jobs as green or red source-test evidence.

**Status:** ACCR-22 remains BLOCKED by hosted runner allocation. Source changes for SEO coverage, CI test-only Supabase config and the stale billing explanation are implemented; exact-head test evidence remains unavailable. The 2026-10-08 historical report is preserved and now has a dated current-state addendum.


### 2026-12-30 11:46 UTC — Customer One implementation branches and first regression proof

- **Backend source of truth:** draft PR #1222, branch `fix/customer-one-backend-current-20261230`, head `e24936e57af14b52039ed3206593867f8b2e065c`. Adds the forward-only staff authority, CRM/invoice RLS, same-business relationship guards and `create_invoice_with_deal(..., p_deal_id)` migration. CI runs are queued; no migration has been applied to any live project.
- Superseded draft PR #1221 was closed without merge; its branch and commits remain preserved.
- **Tester:** draft PR #1214, head `ec3a0809eafaffe5f6601635aa4fcfa836b0ba02`. The earlier baseline run `52741649086` conclusively reproduced admin→owner self-promotion at SQL line 597. The existing ordinary-staff self-promotion and manager-to-owner controls passed immediately before that failure. Additional tests cover direct active-role writes, staff CRM/invoice writes, cross-tenant contact/deal links and manager positive controls.
- **Frontend:** draft PR #1216, head `0ca3f2275351dcceb3e4d467aa457736f16a0c9c`. Adds same-business contact selection for deals, server-verified role resolution, effective-role guards, invoice deal selector, role-gated invoice creation and actionable errors. Type Check passed on prior frontend head `6dac3e08b443dfbc0d239a8551ea9dc4bb921193`; the current head adds the same backend migration file for clean-replay validation. Full current-head CI is pending.
- The exact same migration file is temporarily present in tester and frontend branches solely to let their CI replay the backend schema. PR #1222 remains the sole source-of-truth migration; merge backend first, then the dependent test and frontend branches one at a time.
- Vercel reports `Vercel – fabric` failure due the Hobby build-rate limit. Cloudflare PR Preview reports `preview-disabled` success and `preview` skipped; no Preview deployment is claimed. Keep Free/Hobby; no upgrade.
- No production data, permissions, migrations, edge functions, payments, secrets, DNS, hosting plans or deployments changed.

**Current closure state:** admin→owner escalation CONFIRMED BY CI; backend fix IMPLEMENTED ON DRAFT BRANCH; tester regression suite EXPANDED; CRM frontend contact→deal and invoice deal-link UI IMPLEMENTED ON DRAFT BRANCH; exact backend migration CI PENDING; test/frontend exact-head CI PENDING; production path NOT RUN; release NO-GO.


## 2026-12-30 13:05 WAT — application route sitemap collision fix prepared

### ACCR-17 — internal application route inventory and duplicate-path cleanup

Draft PR [#1223](https://github.com/River-Ways/fabric/pull/1223) targets the current integration branch and adds:

- An AST-backed inventory generator for `src/App.tsx`, expanding the data-driven `appRoutes[]` aliases and recording path pattern, component, wrapper, inherited authentication, module key, redirect target, source line and special server-boundary requirements.
- A CI contract test for expected route counts, duplicate paths, /app authentication inheritance, River Ways platform-admin routes, token-scoped routes and separation from the public marketing sitemap.
- Removal of six generated aliases that collided with explicit routes: `dashboard`, `crm`, `tasks`, `chat`, `settings` and `knowledge`.
- An explicit `/dashboard → /app` redirect, eliminating the previous extra redirect hop. `/knowledge` remains Help Center; the module is `/app/knowledge`.

**Expected candidate inventory (not yet certified):** 183 static declarations (44 root-level, 138 nested children, one index), 28 generated aliases, 211 definitions total, 210 unique non-index path patterns and zero duplicate paths.

**Status:** source correction and AST test implemented in draft PR #1223; exact-head CI and AST result still pending. The existing 216-definition map remains the pre-correction integration snapshot until PR #1223 passes and is integrated. No route changes have reached production.


### ACCR-17 verification note — 13:10 WAT

- PR #1223 candidate head: `e34f81b2a95e5976dfba4357f7cb18e259c3568b`.
- Local `node --check` passed for the AST generator. A focused TSX fixture test confirmed nested /app authentication inheritance, module-key extraction, Help Center route retention, direct dashboard redirect and generated alias expansion with no duplicate paths.
- The actual full `src/App.tsx` count has not yet been executed locally or in CI. Exact-head CI, Launch Performance and Schema Drift jobs are queued with no runner assigned; no full-source count or CI pass is claimed.
- Existing docs map remains the pre-correction 216-definition integration snapshot until PR #1223 passes and is integrated.

### 2026-12-30 — Invoice RPC contract correction

- To avoid PostgREST overload ambiguity, the deal-aware entry point is now `create_invoice_with_deal(..., p_deal_id)`. The legacy `create_invoice(...)` remains a guarded 15-argument compatibility wrapper that delegates to it with a null deal.
- Frontend PR #1216 calls the explicit deal-aware RPC. Tester PR #1214 exercises the compatibility wrapper for staff denial and the deal-aware RPC for manager positive/cross-tenant cases.
- Contract manifests are updated to record both distinct RPC names. Backend PR #1222 remains source of truth; no production migration has been applied.

## 10. Execution delta — 2026-12-30, 13:00 WAT

This section records newly observed exact-head evidence. It supplements the ordered register; it does not silently close any item.

### ACCR-17 — public sitemap and route parity
- PR #1211 (fix/marketing-sitemap-booking-indexability-20261230) removes non-canonical /signup, generic /book, unverified /knowledge and retired /security alias URLs from the sitemap; source count is 46.
- Generic /book redirects to https://avenize.com/contact; business-specific /book/:slug remains available. Retired /security and nested paths redirect to the canonical security answer.
- Exact-head CI at prior commit 7ce37644b17c697ec4e354e13dd0ca8882eace42 failed because tests/frontend/lib/workerMarketingRouting.test.ts still expected /book to return HTTP 200. This was a stale test expectation, not a reason to revert the canonical redirect.
- Corrected the worker routing test on PR #1211 and committed 004615ac9a9e2abaa03045fe53b22889cdefb4a4: generic booking now asserts HTTP 308 and exact contact destination; retired security alias asserts HTTP 308 and canonical security destination.
- New exact-head workflow runs for 004615a are queued (Launch Performance, Brand Constitution, Schema Drift, CI and Cloudflare PR Preview). They are not passes yet. A previous Vercel Preview was READY for the prior PR head, not this updated commit. Vercel Free/Hobby deployment quota failures remain visible; no upgrade authorized.

### ACCR-04 — platform administration authority
- PR #1212 (fix/security: enforce active River Ways platform-admin roster) defines one authority: active platform.riverways_admins(user_id, active) membership plus native Supabase JWT aal2. Legacy email allowlists do not independently grant privilege; absent roster fails closed. Customer business roles are not platform roles.
- The candidate migration 20261230110000_platform_admin_active_roster_authority.sql and database regression suite now explicitly test anonymous, subject-only, AAL1, AAL2, inactive, legacy-email-only and ordinary customer identities, as well as browser-role access to the roster.
- Prior run 52713632836 on the earlier SEO branch failed the service-role RPC migration suite because its platform-admin positive fixture supplied an authenticated JWT without aal2. The current PR #1212 test fixture has been updated to set AAL1 for the negative case and AAL2 for the positive case. This is a legitimate test-fixture alignment with the new security contract; do not weaken the AAL2 guard.
- No workflow run was returned for PR #1212 head 3a2be59650fd2facc4e4cba370e082ae3fcc898d at the time of this update. Fresh migration replay, database regression, frontend tests, effective ACL review and external production-roster continuity verification remain OPEN. No production migration or roster mutation performed.

### ACCR-01 / ACCR-22 — workflow evidence
- On prior PR #1211 head 7ce37644b17c697ec4e354e13dd0ca8882eace42, Schema Drift failed at migration-test due to the missing AAL2 fixture claim; CI had 1,426 passing tests and one failing worker-routing expectation (1,427 total), while Build and Playwright downstream jobs were skipped.
- The new #1211 head 004615a has five workflow runs queued. Do not count queued runs as success. Record exact run/job IDs and outcomes when they complete.
- PR #1210 remains the documentation-only ACCR control PR; PR #1211 and #1212 remain separate draft implementation PRs. Preserve this separation until exact-head checks and independent review pass.

### Current next actions
1. Observe and diagnose the queued exact-head workflows for PR #1211; fix only root-cause failures and rerun the affected checks.
2. Ensure PR #1212 receives exact-head CI; if no run is created, investigate workflow trigger/branch policy rather than asserting validation.
3. Complete independent review of the platform roster + AAL2 migration, especially external roster availability, function ACLs and service-role provisioning continuity.
4. Keep all three PRs draft and unmerged until required evidence is complete. No production release, DNS change, live payment or production data mutation is authorized by this execution delta.

## 11. Execution delta — 2026-12-30, 13:25 WAT

### ACCR-17 — PR #1211 exact-head workflow outcomes
- Exact head remains `004615ac9a9e2abaa03045fe53b22889cdefb4a4`.
- Schema Drift: `shadowed-columns`, `schema-drift`, `dead-ui`, `design-constitution`, `pricing-constitution`, `contract-manifest` and `governance` completed successfully; `migration-test` failed.
- CI: Type Check, Schema Drift Check, Edge Functions Type Check, Python Security/Manifest, Session Lifecycle Contract, Agent Harness, Lint, UX Gate, Anti-Slop, Design Constitution, Localization and UI Contract passed. `Migrations Apply Clean` failed. UI/UX Constitution passed. Unit Tests were still in progress at last poll. Do not call the workflow green while migration apply failed and unit tests remain incomplete.
- Launch Performance completed successfully. Cloudflare PR Preview remains disabled/skipped; this is not a Preview deployment.
- Both database failures are the same root cause: the pre-existing service-role bridge `control_plane_set_riverways_admin` inserts newly activated roster members with `mfa_required=false` and reactivates existing rows without setting it true. The database regression correctly rejects that bypass.

### ACCR-04 — platform-admin bridge root-cause correction
- Inspected source migration `20260913000000_control_plane_certification_admin_bridge.sql`: the control-plane bridge provisioned `mfa_required=false`, contradicting the newly adopted AAL2-required operator policy.
- Corrected PR #1212 migration `20261230110000_platform_admin_active_roster_authority.sql` to replace the bridge: activation now inserts `mfa_required=true`, and reactivation explicitly sets `mfa_required=true`; deactivation remains fail-closed and unchanged. Service-role-only EXECUTE grants are preserved; anon/authenticated grants remain revoked.
- Fix commit: `fb4d7016e833617dddb955c44cdb828bf96daa99`. This is an implemented source correction, not yet verified. No PR Actions run was returned for the new head at the time of this update. Fresh migration replay and the exact database suites remain required.
- Do not weaken the AAL2 requirement or simply change the test expectation. The provisioning bridge itself had to be brought into alignment with the policy.
- PR #1212 remains draft/unmerged. External production roster provisioning and continuity remain separate release prerequisites.

### ACCR-01 — current blocking evidence and next actions
1. Wait for PR #1211 Unit Tests to finish; retain its migration-test and migrations-apply failures as open until the dependent bridge fix is validated on the exact integration head.
2. Obtain exact-head workflow execution for PR #1212 commit `fb4d7016e833617dddb955c44cdb828bf96daa99`; no PR or push run was returned immediately after the commit.
3. Verify the bridge fix through clean full migration replay and the database suites that exercise activation, reactivation, AAL1 denial and AAL2 access; then independently inspect effective function ownership and ACLs.
4. Keep PR #1210, #1211 and #1212 draft/unmerged. No production migration, roster mutation, release, DNS, payments, secrets or paid Vercel plan change.


## 12. Execution delta — 2026-12-30, 12:33 WAT

### ACCR-21 — Vercel deployment policy implementation (PR #1224)
- Draft PR: https://github.com/River-Ways/fabric/pull/1224, branch `fix/vercel-target-policy-20261230`, based on the SEO/public-page candidate branch from PR #1178. Current recorded PR head at this update: `0cd6fd5df873226cfd3977bf279dd309d0d3e454`. It remains draft and unmerged.
- Vercel account inspection confirmed the `fabric` project carries `avenize.com` and `app.avenize.com`; `fabric-live` has no Avenize custom domains and is not the selected project.
- Default deploy is now Vercel Preview using pinned CLI `69.11.0`; Cloudflare commands remain explicit legacy maintenance/rollback. Vercel automatic Production deployment from `main` stays disabled.
- Production promotion guard now requires explicit approval, exact-head Preview evidence, pre-deployment release certification, security-header parity, an approved 40-character SHA, clean checkout on `main`, and a non-CI operator invocation. Post-deployment Production evidence is kept separate to avoid a circular pre-deploy gate.
- Vercel routing/header contract now includes apex and Preview marketing roots, app-host SPA routing, app-root redirect, payment return query forwarding, generic `/book` redirect, legacy host redirects, app/Preview noindex, private app caching, immutable assets and CSP permission for `connect.facebook.net` (Meta Pixel). The legacy Worker CSP was aligned for rollback; this is source-only and not deployed.
- Added `scripts/verify-vercel-preview.mjs` to probe the actual Preview for marketing root, pricing, app shell, login, CSP/security headers, app cache, immutable assets, payment return, booking redirect and unknown-path 404 behavior. The build gate checks the static route/header contract; runtime proof is still required.
- The Vercel deployment API returned HTTP 402 because the Free deployment/API limit exceeded 100 deployments in 24 hours. No exact-head Preview was created. No paid plan, quota bypass or paid service was used. Do not retry until quota availability is confirmed.
- The legacy Cloudflare PR Preview workflow is now manual-only. One earlier run, `52748654711`, triggered on the first PR head remains queued; monitor it. If it executes, identify and remove only its isolated preview Worker. No production route is involved.
- Latest PR #1224 Launch Performance, Acquisition Readiness and Brand Constitution runs are queued; none is a pass yet. The earlier runs on the first head were cancelled after branch movement. The exact-head workflow run/job evidence must be recorded when complete.
- **Current status:** Vercel deployment policy and source checks are IMPLEMENTED on the draft PR; exact Preview runtime validation is BLOCKED by the Free quota; Production certification/cutover is NOT READY. Cloudflare remains current production origin and rollback. No DNS, production Worker route, Production deployment, customer data, migration, payment or secret changes were performed.

### ACCR-21 — next acceptance sequence
1. Observe the queued exact-head PR #1224 workflows and repair source defects only; do not count queued/cancelled jobs as passes.
2. Wait for the Vercel Free deployment limit to reset; deploy the exact candidate SHA to the `fabric` Preview project only.
3. Run `npm run verify:vercel-build` and `VERCEL_PREVIEW_URL=https://[exact-preview].vercel.app npm run verify:vercel-preview`; if Deployment Protection is enabled, provide the bypass secret only through the environment and never print it.
4. Independently compare live Preview response headers and routes with the current Worker, including CSP/Meta Pixel, HSTS, app noindex/cache, assets, payment return and unknown marketing paths.
5. Only after all required gates pass, record `AVENIZE_VERCEL_PREVIEW_EVIDENCE=PASS`, `AVENIZE_SECURITY_HEADERS_EVIDENCE=PASS`, `AVENIZE_RELEASE_CERTIFICATION=PASS` and the exact `AVENIZE_APPROVED_RELEASE_SHA`. Post-deployment `AVENIZE_PRODUCTION_EVIDENCE=PASS` is recorded only after a separately approved Production promotion and live origin verification.
6. Keep DNS and the current Cloudflare Worker untouched until a reversible, independently reviewed cutover plan and explicit production authorization exist.


## 13. Execution delta — 2026-12-30, application route map and security evidence

### ACCR-18 — application route sitemap
- The AST-backed route inventory and six-route collision correction from draft PR #1223 have been copied into the controlled Vercel/SEO candidate PR #1224, branch `fix/vercel-target-policy-20261230`.
- Candidate source: `src/App.tsx` blob `fe97f791b3848d1ed08885553dbec59df6b835ca`; generator: `scripts/generate-route-access-inventory.mjs` blob `ff37b798a33a9628ce531c959d727ef4b33cc952`.
- The candidate removes six generated aliases (`dashboard`, `crm`, `tasks`, `chat`, `settings`, `knowledge`), preserves explicit legacy redirects, adds one-hop `/dashboard → /app`, and preserves public `/knowledge` as Help Center. The authenticated Knowledge module remains `/app/knowledge`.
- CI now runs the AST route count/boundary check, generates `docs/operations/generated/application-route-inventory.json`, and uploads it as a 14-day artifact. Exact-head CI and artifact inspection are still pending; do not certify the 211 count until that run passes.
- The public sitemap remains separate: current SEO candidate has 46 public canonical URLs; no authenticated app, platform-admin or token routes are permitted there.

### ACCR-23 — scanner reproducibility and safe evidence
- Pinned Gitleaks `v8.30.1`, TruffleHog `v3.101.0` (GHCR image), and MobSFscan `1.2.0` in the security workflows.
- Gitleaks scans now write a redacted JSON report and upload it even when findings cause the scan to fail. TruffleHog output is piped through `jq` to retain detector/verification/source metadata only, excluding raw secret fields, then uploaded as JSONL. This creates evidence for fingerprint-level classification without publishing secret values.
- The reports have not yet been generated on the current exact head. The approximately 150 historical Gitleaks matches remain OPEN until each is classified. No credentials have been rotated based solely on unverified matches.

### Current next actions
1. Allow the current exact-head PR #1224 CI/Brand/Launch/Acquisition workflows to complete; fix only evidence-backed failures and avoid pushing while required runs are in progress.
2. Inspect the generated app-route JSON artifact and update exact line references in the human-readable route map.
3. Download the redacted Gitleaks and TruffleHog artifacts from the new security run; classify findings without exposing raw values.
4. Continue to hold Vercel Preview runtime validation until the Free deployment/API quota resets; do not upgrade or retry the deployment API while the cap is active.


## 12. Execution delta — 2026-12-30, 13:45 WAT

### ACCR-17 — signup indexability contradiction corrected
- Re-inspected PR #1211 after its earlier sitemap edit and found a remaining contradiction: `/signup` had been removed from `public/sitemap.xml` but was still included in `RouteMeta.PUBLIC_ROUTES`, explicitly emitting `index, follow` on the marketing host. The source comment and sitemap exclusion did not make it noindex.
- Corrected `src/components/RouteMeta.tsx`: removed `/signup` from the indexable route allowlist and removed its dedicated SEO metadata entry. Signup now falls through to the noindex default.
- Corrected `tests/frontend/lib/routeMeta.test.ts`: signup is now explicitly in the auth-utility noindex cases, with a source assertion that `RouteMeta` does not re-add it to the public indexable set.
- Commits: `7c6eb9927023120cda163e4d7666ef8c0d575265` (implementation), `8e06e1f2661c3d77c80ccb19d289a3b4de50e551` (regression test). Read-back confirmed the test asserts `/signup` is not public.
- Exact-head Actions runs were not returned for `8e06e1f2661c3d77c80ccb19d289a3b4de50e551`; this is implemented, not yet verified. PR #1211 remains open/draft. GitHub currently reports it mergeable, but the branch is 29 commits behind the current integration tip; re-check the final merge base and exact-head CI before any integration.

### ACCR-04 — platform roster authority: newer integration supersedes stale branch proposal
- Reconciled PR #1212 against the current integration branch tip `ca13a547768f4834695f545a15a17b60b8ac4c6a`. The PR head is `11d3d52c9e6181468de5de5bd0582e7e393227b8`; compare reports 55 commits ahead and 29 behind, with a divergent history and GitHub reports not mergeable.
- Current integration already contains later, distinct forward migrations:
  - `20261230200000_platform_roster_authority_closure.sql`: canonical `is_riverways_admin()` checks the protected user-ID roster and enforces AAL2 when that roster row requires MFA; `is_platform_admin()` delegates to it.
  - `20261230210000_platform_operator_mfa_provisioning.sql`: service-role provisioning validates the signed JWT role via `auth.jwt()->>'role'`, requires a non-null user ID, and persists `mfa_required=true` on new activation/reactivation with a post-write assertion. Deactivation remains separate.
- The current integration policy is intentionally staged: existing roster entries retain their recorded MFA policy until enrollment/recovery readiness is verified; newly activated/reactivated operators are MFA-required. The stale PR #1212 proposal's unconditional AAL2 check and earlier `auth.role()` bridge implementation must not be blindly overlaid because that would bypass the current staged policy and risk existing-operator lockout.
- Current integration database regression `tests/database/18_service_role_rpc_claim_guards.sql` exercises service-role provisioning, persisted MFA requirement, AAL1 denial for MFA-required operators, AAL2 authorization, inactive-member denial, customer denial and service-role function grants. Its current source includes diagnostic reporting of the effective function and table triggers when MFA persistence fails.
- No Actions run was returned for the current integration tip through the connected GitHub query. The newer migrations and tests are source evidence only here; do not claim they have passed CI or live roster verification.
- Decision: preserve PR #1212 and its branch for audit history, but do not merge or rebase it wholesale. Treat the current integration migrations as the source of truth and independently validate them on the exact integration candidate. Any missing coverage should be added as a narrow follow-up against current integration, not by reviving the divergent branch.

### ACCR-01 — updated next actions
1. Run exact-head CI for PR #1211 after the signup noindex correction; complete rendered/browser checks for all public marketing pages, including pricing, industry pages, Growth and legal pages, and verify canonical/robots/sitemap parity.
2. Keep PR #1212 unmerged. Independently validate the two current integration platform-roster migrations and database tests, including role-claim behavior under SECURITY DEFINER, persisted `mfa_required`, grants, staged enrollment and recovery continuity.
3. Reconcile ACCR-001 itself with the latest integration tip before any future register branch integration; do not overwrite the intervening privacy/roster work.
4. Continue the remaining critical pre-Ads workstreams in dependency order. No production migration, roster mutation, payment, DNS change, secret disclosure, paid-plan change or production release.


## 13. Execution delta — 2026-12-30, 14:00 WAT

### ACCR-17 — marketing page content-depth audit
- Audited the current integration source for the public pages in the marketing route family. This is a JSX/HTML source-structure audit, not a rendered-browser count.
- Initial semantic `<section>` counts from the current integration snapshot:
  - LandingCanonical: 7
  - Pricing: 3
  - GrowthTools: 4
  - IndustryPage: 1
  - PublicAnswers: 1
  - PublicCompare: 1
  - GrowthResources: 2
- These counts identify a structural-depth gap in several high-intent public pages. The single-section article/detail components may contain nested content, but they do not yet demonstrate the requested six-to-seven meaningful section structure. Rendered DOM review is still needed to distinguish genuine content sections from wrappers/cards.
- Draft PR #1225 [feat(marketing): deepen pricing page decision guidance](https://github.com/River-Ways/fabric/pull/1225) adds three meaningful sections to Pricing, bringing it from 3 to 6 explicitly marked content sections: plan-fit guidance, pricing transparency, and payment/activation explanation. It adds source regression coverage for the six markers and accessible heading relationships.
- PR #1225 head `90d774a73616c6e903f05b7aab573bcbe638b617`; implementation commit `6ac109854a0b0ce364af82549bfa1e72b357907a`; test commit `90d774a73616c6e903f05b7aab573bcbe638b617`. Source read-back confirms six unique markers. Exact-head CI and rendered/browser/mobile acceptance are not yet evidenced. PR is draft/unmerged.
- Remaining page-depth work: GrowthTools (4), IndustryPage (1), PublicAnswers (1), PublicCompare (1), GrowthResources (2). Do not count navigation, footer, cookie UI, generic CTA strips or decorative wrappers as meaningful sections.

### ACCR-07 — pricing governance: material source-of-truth discrepancy identified
- The user's approved regional conversion rule is ₦1,500 per US$1, with Nigerian regional prices derived from the approved USD catalogue.
- Current integration migration `20260915000000_international_usd_pricing.sql` seeds USD founding monthly prices of $19, $59, $149, $299 and $699 for Starter, Team, Business, Pro and Scale.
- Current integration migration `20260818200000_pricing_engine.sql` seeds NGN founding monthly prices of ₦15,000, ₦48,000, ₦112,000, ₦186,000 and ₦380,000. These do not equal the approved USD catalogue multiplied by ₦1,500. The implied NGN amounts under that rule are ₦28,500, ₦88,500, ₦223,500, ₦448,500 and ₦1,048,500 respectively.
- The same mismatch exists in annual amounts: the USD annual catalogue is $190, $590, $1,490, $2,990 and $6,990; applying ₦1,500/USD yields ₦285,000, ₦885,000, ₦2,235,000, ₦4,485,000 and ₦10,485,000. Existing NGN founding annual values are ₦150,000, ₦480,000, ₦1,120,000, ₦1,860,000 and ₦3,800,000.
- This is a pricing-governance blocker, not merely a display issue. The pricing table is intended as the source of truth, but the current Paystack plan catalog sync reads founding NGN fields and the `usd_monthly_cents`/`usd_yearly_cents` columns directly; it does not use the same founding/future selection logic as the pricing RPC. The Paystack reconcile path uses server-side `plan_price_cents` / `plan_price_usd_cents`, so these paths must be reconciled before any amount changes.
- Do not patch only the frontend or change a single seed. The full correction must cover the authoritative pricing catalogue, NGN/USD price derivation, future-price schedule, checkout and reconciliation RPCs, provider plan sync, subscription creation and price-lock renewals, quotes/invoices, discounts, VAT and audit evidence.
- No commercial amounts, payment provider plans, subscriptions, invoices or production data were changed. Treat this as P0 implementation work in a draft branch only; production price changes require a separately reviewed release and customer-impact plan.

### ACCR-01 — revised execution order
1. Finish exact-head CI and rendered verification for PR #1211; the signup noindex correction is implemented in commits `7c6eb99` and `8e06e1f`, but not yet verified.
2. Validate PR #1225 exact-head CI and rendered section count; then bring the remaining four thin public page templates up to the meaningful-content floor.
3. Start a focused pricing-governance implementation on current integration: first map every read/write price path and prove a single canonical calculation contract before changing stored prices or provider mappings.
4. Independently validate the current integration platform-roster migrations `20261230200000` and `20261230210000`; keep divergent PR #1212 unmerged.
5. Continue the remaining pre-Ads critical workstreams in dependency order. No production price mutation, migration, payment, DNS, secrets, paid-plan change or release.


### ACCR-04 — PR #1212 moving-head reconciliation — 14:05 WAT
- Re-polled the PR after the earlier register update. Its latest head has moved again to `7f7ae208de8b9396ed924384122b5613234224ed`; do not use the previously recorded `11d3d52` as its current head.
- Against the latest integration tip `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4`, GitHub compare reports the PR branch is 72 commits ahead and 31 behind, divergent; GitHub still reports not mergeable. It retains 17 changed files, including the stale `20261230110000_platform_admin_active_roster_authority.sql`.
- The two later integration migrations `20261230200000_platform_roster_authority_closure.sql` and `20261230210000_platform_operator_mfa_provisioning.sql` remain the current source of truth. No rebase, cherry-pick, base retarget, merge or production action was performed.
- PR #1212 remains draft/unmerged and must be reconciled into a narrow new change only if the current integration candidate is found to lack a required control or test. Preserve the old PR for audit history.


---

## 15. Pricing governance implementation — PR #1226

**Priority:** P0 — pre-Ads commercial correctness  
**Candidate:** [PR #1226](https://github.com/River-Ways/fabric/pull/1226), branch `fix/authoritative-pricing-fx-governance-20261230`  
**Base:** `integration/avenize-master-workstream-20261228` at `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4`  
**Candidate head:** `5f4355543dab081f618407201cbbdfa73ab5531d`  
**Compare:** 6 commits ahead / 0 behind; GitHub reports mergeable. PR remains draft.

### Finding

The existing pricing paths were not governed by one effective-price calculation:
- NGN `plan_price_cents` had hard-coded fallback amounts from the old NGN seed.
- Paystack plan-catalog sync read legacy NGN founding columns and USD mirror columns directly.
- Paddle checkout independently selected USD founding/future columns.
- The public catalogue and checkout RPCs could therefore resolve different amounts.

### Implemented in candidate

- Adds `pricing_fx_policy` with the approved NGN 1,500 / USD 1 policy.
- Adds append-only `pricing_fx_policy_events` to audit policy changes.
- Adds `avenize_plan_price_minor_units(plan, cycle, currency)` as the shared effective-price resolver.
- Re-routes `plan_price_cents`, `plan_price_usd_cents` and `get_pricing_tiers` through the resolver.
- Removes the stale hard-coded NGN fallback by replacing the legacy RPC implementation.
- Updates Paddle checkout and Paystack recurring-plan sync to consume canonical catalogue prices.
- Keeps VAT separate from base catalogue pricing.
- Adds frontend source-contract tests and a database regression test for the FX relationship and Starter conversion.

### Commercial invariants / safeguards

- USD founding and future prices remain the commercial source catalogue.
- NGN minor units are derived as USD cents × 1,500 = NGN kobo.
- Starter expected NGN founding values: ₦28,500 monthly and ₦285,000 yearly (2,850,000 / 28,500,000 kobo).
- Future-price activation remains controlled by `founding_period_ends_at`; this candidate does not activate an increase.
- Existing subscriptions, payment transactions, invoices, quotes and customer snapshots are not rewritten.
- No provider API calls, provider plan creation, production data mutation or deployment occurred.

### Verification still required

1. Exact-head frontend/unit and edge-function type checks.
2. Clean migration replay on an isolated database, including the full historical chain.
3. Execute `tests/database/19_authoritative_pricing_fx_governance.sql` against that database.
4. Validate RPC grants and behaviour under anon, authenticated and service-role claims.
5. Verify Paystack plan sync dry-run output against the canonical catalogue without creating provider plans.
6. Verify Paddle configured-price comparison against the canonical USD resolver without creating a transaction.
7. Independent review of migration security, policy-change governance, rounding and customer price-lock invariants.
8. Update the public pricing page / VAT / quote and invoice paths if their source audit reveals any remaining direct reads of legacy columns.

**Status:** IMPLEMENTED IN DRAFT; not yet verified, independently validated, certified, merged or released. Production pricing remains unchanged.


---

## 16. Exact-head close-and-confirm diagnostic — 2026-12-30, 14:57 WAT

**Control candidate:** draft PR #1164, `integration/avenize-master-workstream-20261228`  
**Exact integration SHA:** `c101912e5a7f7f862bac64585211c4bd07b0e5c6`  
**Actions event:** `pull_request`; runs were fetched against this exact SHA.  
**Production state:** unchanged. No merge, production deployment, migration, payment, customer-data mutation, DNS change, secret disclosure or paid-plan change was performed.

### ACCR-01 — exact-head workflow reconciliation

Completed successfully on this SHA:
- Agent Harness Gate — run `52763917414`
- Standalone Feature Completeness Gate — `52763917274`
- Cloudflare PR Preview workflow — `52763917543` (**workflow success only; not Vercel Preview evidence**)
- Brand Constitution — `52763917495`
- Dependency Review — `52763917371`
- Chain Verification — `52763917264`
- Store Readiness — `52763917533`
- Launch Performance — `52763917229`
- Capability Foundation Gate — `52763917342`
- ASAL-5 Security Gate — `52763917320`
- CodeQL — `52763917310`
- UX Tests — `52763917369`

Not passed:
- CI — run `52763917296`, cancelled.
- Acquisition Readiness Evidence — `52763917222`, cancelled.
- Mobile Native Build — `52763917335`, cancelled.
- Adversarial Security Battery — `52763917386`, failed.
- Operationalization — `52763917321`, failed.
- Launch Security — `52763917223`, failed.
- Schema Drift Check — `52763917265`, failed.
- Free Security Certification — `52763917198`, failed.

The Vercel commit status for this integration SHA is failure with the Free-plan build-rate-limit target. This is an external quota block, not a source-code build failure; retain the Free/Hobby plan and do not retry or upgrade while the cap is active.

### ACCR-03 — one generated-artifact defect explains two failing workflows

The exact-head Operationalization job ran the test suite successfully: **155 test files and 1,432 tests passed**. Its final cleanliness check failed because the canonical generators changed exactly two tracked files:
- `supabase/constitution/rpc-manifest.json`
- `supabase/contract/production_contract.json`

Schema Drift's only failed job was `contract-manifest`; it reported the same two-file delta. Both changes update the `defined_in` migration provenance for `control_plane_set_riverways_admin` to the later final-order platform-operator MFA migration. The other Schema Drift jobs passed: dead-ui, pricing-constitution, migration-test, design-constitution and schema-drift. Shadowed-columns also passed; governance was skipped, not passed.

**Closure action:** regenerate both artifacts with the canonical generators on the controlled source branch, inspect the complete diff and security classification, commit the generated outputs, then rerun Operationalization and Schema Drift on the new exact head. Do not hand-edit generated JSON. This is one shared root cause, not two independent product defects.

### ACCR-23 — security findings separated from scanner execution

- Semgrep ran 412 rules across 1,577 files and reported **zero findings**.
- The Adversarial Security Battery and Launch Security failures are caused by control 2, historical Git secret-pattern matches. The audit explicitly reports **zero current-tree hits**. The matched historical blobs include documentation/test examples containing scanner-pattern strings and the scanner's own pattern definitions. This is not evidence that an active credential exists, but it is not yet a pass: each fingerprint must be classified against the exact blob/context and verified-secret status. Preserve the scanner and its negative controls; do not suppress the control wholesale.
- The Launch Security audit also retains WARN states for effective RLS/grants, route authorization, tenant isolation, mass assignment, native auth throttling, mandatory bot protection and per-route input validation. A migration marker or source assertion is not proof of effective production controls.
- In the Adversarial Security Battery, authorized Nuclei and OWASP ZAP dynamic scans were **skipped**. No dynamic-scan pass is claimed.
- Free Security Certification passed TruffleHog, OpenSSF Scorecard, Gitleaks, Dependency Review, npm high/critical audit and CodeQL. The npm audit reported zero vulnerabilities. MobSFscan failed on the Android minimum API level 24 finding (scanner recommendation API 29 or higher); screenshot protection was INFO and client-side role checks were warnings. The minimum supported Android version is a product-compatibility decision: assess device/user impact before raising minSdk. Client-side role checks must never be treated as authorization; verify the corresponding server-side RLS/RPC boundaries independently.

### ACCR-21 / ACCR-22 — Preview and pipeline truth

- The Cloudflare PR Preview workflow's green result above is not a Vercel Preview deployment and does not satisfy the selected Vercel hosting acceptance.
- The Vercel status remains blocked by the Free-plan deployment/build quota. No paid upgrade or quota bypass is authorized.
- Cancelled CI, Acquisition Readiness and Mobile Native Build workflows remain open evidence gaps. A cancelled job is not a pass.

### Revised immediate execution order

1. **ACCR-03:** regenerate and review the two canonical manifests; rerun Operationalization and Schema Drift on a new exact integration SHA.
2. **ACCR-23:** classify every historical secret fingerprint and inspect the redacted scanner artifacts; keep control 2 open until all fingerprints are accounted for. Review the MobSF API-level finding and preserve the minSdk compatibility decision explicitly.
3. **ACCR-04/05/06:** independently verify effective RLS, grants, staff identity, invitation and session boundaries against current integration; use disposable identities only for writes.
4. **ACCR-01/22:** rerun the mandatory CI and acquisition workflows on one stable exact SHA; recover cancelled evidence and ensure required downstream jobs actually execute.
5. **ACCR-21:** wait for Vercel Free quota reset, then perform guarded Preview validation only. Do not change Production, DNS or Cloudflare origin.
6. Continue P0 customer workflow, pricing, payment/entitlement and Ads Gate closure in dependency order; keep all feature PRs draft until exact-head evidence and independent review pass.

**Status vocabulary remains strict:** successful individual jobs are VERIFIED only for the exact SHA and scope they tested. The integration candidate is not yet INDEPENDENTLY VALIDATED, CERTIFIED or RELEASED.


---

## 17. Production security inventory and regression test — 2026-12-30

### Canonical project identification

Repository configuration and live project inventory identify `kgsgqvatyleetyquffya` as the canonical live Avenize Supabase project. The separate `dirvyyngmsmphtgvkjoh` project is explicitly named `avenize-staging` and currently has only three recorded migrations; it is not a substitute for production evidence.

### Read-only live catalog verification

Executed catalog-only SQL against `kgsgqvatyleetyquffya`. No customer rows were read or changed; no schema, grants, data, secrets, provider settings, or deployment were modified.

Observed:
- 540 public tables; **zero** public tables without RLS.
- 548 public relations; **zero** public views/materialized views lacking `security_invoker=true`.
- 665 public functions; 563 are SECURITY DEFINER; **zero** SECURITY DEFINER functions lack a fixed `search_path`.
- 14 anon-executable SECURITY DEFINER function signatures; they exactly match the explicitly reviewed public/pre-auth surface: public pricing/country/currency/SSO reads and token-gated portal, quote and signature operations.
- 323 SECURITY DEFINER functions are executable by `authenticated`; this is a large review surface, not by itself proof of a vulnerability. Existing RPC authorization and two-tenant behavior suites remain required.
- `public.security_audit_log` has RLS enabled, no client-facing policies, and no direct SELECT/INSERT/UPDATE/DELETE privileges for anon or authenticated. Its deny-all posture is preserved.

The new SQL regression test `tests/database/46_public_security_definer_inventory.sql` was executed against the canonical live project and completed successfully. It reads catalog metadata only and asserts:
1. all public tables retain RLS;
2. all public views retain `security_invoker=true`;
3. every public SECURITY DEFINER function pins `search_path`;
4. anon-executable SECURITY DEFINER RPCs exactly match the 14-signature reviewed allowlist;
5. eight token-based public RPCs retain the minimum 32-character token guard;
6. `security_audit_log` remains inaccessible to anon/authenticated clients.

### Regression wiring

Draft PR #1228: https://github.com/River-Ways/fabric/pull/1228  
Branch: `fix/security-definer-exposure-inventory-20261230`  
Head SHA: `029a3d4c78ba9eeb16d4b643d0d624872a817453`  
Base: `integration/avenize-master-workstream-20261228` at `1c372edaf882a5a2ccbeec8e825ab862a05c6f91`.

Changes:
- adds database regression test #46;
- adds it to `scripts/verify-local-ci.sh`;
- wires it after RPC authorization audit in the clean-migration `Schema Drift Check` workflow.

**Current status:** production catalog assertions VERIFIED read-only; PR implementation submitted as DRAFT; clean-migration CI and independent review NOT YET VERIFIED. The PR's Vercel checks are blocked by the existing Free-plan build-rate limit. No attempt to upgrade or bypass the limit was made.

### Security audit interpretation

This evidence closes the structural question of whether public tables have RLS, public views bypass RLS, SECURITY DEFINER routines pin their search path, or unexpected anonymous SECURITY DEFINER RPCs exist. It does **not** certify every table policy's tenant predicate, every authenticated SECURITY DEFINER function's caller authorization, every route's strict input allowlist, or Auth CAPTCHA/rate-limit configuration. Keep launch-security controls 6, 7, 8, 11, 12 and 14 open until their route-/tenant-/configuration-specific tests and evidence pass.

### Integration candidate status refresh

- Last completed integration head with Operationalization success: `6fcf5365bf1884db541c99c3879f067aa9f9a408`.
- Current integration PR #1164 head at this refresh: `1c372edaf882a5a2ccbeec8e825ab862a05c6f91`; its CI, Schema Drift, security, acquisition, mobile and UX workflows have been re-triggered and are still queued/in progress. Do not carry the prior SHA's pass forward as a pass on this newer head.
- The prior generated-artifact cleanliness failure remains resolved on the completed `6fcf...` candidate; the newer head's Operationalization rerun is pending.

**Next ordered actions:** (1) let current integration workflows finish; (2) obtain the new PR #1228 migration-test run and fix any replay/allowlist mismatch; (3) independently review the 14 public RPCs and 323 authenticated SECURITY DEFINER routines by risk tier; (4) continue tenant-behavior and mass-assignment tests; (5) verify Supabase Auth rate limits and mandatory bot protection before public paid acquisition.


---

## 18. P0 live public-booking migration gap — supersedes the earlier 14-RPC test baseline

The earlier section 17 described a 14-signature public SECURITY DEFINER baseline. That was incomplete because the current source branch contains an additional, later public-booking migration. The correct clean-chain allowlist is **17** signatures.

### Exact live finding

The canonical live project `kgsgqvatyleetyquffya` has 498 recorded migrations. Its latest recorded migration is `20261225210000_refund_integrity`. The source integration branch contains `supabase/migrations/20261227000100_public_booking_rpc_lockdown.sql`, which is not recorded in the live migration ledger.

Read-only catalog inspection confirms:
- `public.get_public_booking_page(text)`: absent.
- `public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid)`: absent.
- `public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)`: present as SECURITY DEFINER with fixed search_path, but anon EXECUTE is false (authenticated EXECUTE is true).

The current `src/pages/PublicAppointments.tsx` invokes all three RPCs. Its initial page load depends on the two missing read RPCs; its submission path depends on the writer being executable by anonymous visitors. **The live public booking flow is therefore not operational for anonymous customers.** This is a concrete P0 customer-facing gap, not merely a scanner warning.

### Existing migration is the intended correction

The pending migration:
- adds the two narrowly scoped public booking read RPCs;
- grants anon/authenticated EXECUTE only on those three explicit public booking RPCs;
- pins empty search_path on all three;
- hardens the atomic writer with future-time validation, staff-to-business validation, transaction-level slot serialization, and no overwrite of an existing client's profile;
- removes anonymous direct table access and legacy anonymous policies from the booking tables;
- removes anonymous access to `user_xp` while preserving authenticated owner-scoped CRUD;
- removes unnecessary authenticated structural/maintenance privileges.

No migration was applied to production. Applying it is a live schema/privilege change and remains separately gated until clean-chain CI, full migration review, backup/rollback rehearsal, and explicit production authorization are satisfied.

### Regression coverage

- Existing `tests/database/45_public_booking_surface_lockdown.sql` already asserts the intended three anon RPCs, no direct anon table access, empty search_path, and writer integrity.
- New `tests/database/46_public_security_definer_inventory.sql` now uses the corrected 17-signature allowlist.
- The corrected test was executed against live production and **failed closed with exactly the three expected booking RPC gaps** above. It did not write data or change schema.
- PR #1228 now wires tests #45 and #46 into the clean-migration Schema Drift job and test #46 into local database verification.

Draft PR #1228 head: `8a2ac3cf00e4f310aec78a138dddd0684f6a958d`.  
URL: https://github.com/River-Ways/fabric/pull/1228

**Status:** LIVE GAP CONFIRMED; FIX EXISTS IN SOURCE MIGRATION; MIGRATION NOT APPLIED; CLEAN-CHAIN CI PENDING; NOT CERTIFIED/RELEASED.

### Next actions
1. Let current integration-head migration replay and CI finish.
2. Require PR #1228's clean-chain test #45 and #46 to pass on the exact head.
3. Independently review the migration's ACL changes, empty search_path, slot-lock strategy, staff binding and client no-overwrite invariant.
4. Rehearse migration ordering and rollback/restore procedure without touching live production.
5. Obtain explicit authorization before applying the migration to the live project.
6. After authorized application, verify migration ledger, function signatures, ACLs, public booking page load and an end-to-end controlled booking with disposable business/customer data; never use a real customer or payment for the test.

**Do not call public booking fixed until these steps pass.**


---

## 19. Regression gate integrated into master candidate — 2026-12-30, 14:52 WAT

The security inventory regression is no longer only on a detached feature branch. It is now part of the controlled integration candidate.

**Integration PR #1164 current exact head:** `226ab317b1177d741c88f7ecf7269cd78fc39b42`  
**Previous integration commit adding the regression:** `c5bbc00b68144c9a464cead95e7477580328be1c`  
**New user-authored follow-up commit:** `226ab317b1177d741c88f7ecf7269cd78fc39b42` — adds database coverage for the hardened public SECURITY DEFINER search-path boundary.

Integrated changes:
- `tests/database/46_public_security_definer_inventory.sql` — 17-signature anon RPC allowlist, public table RLS, invoker views, SECURITY DEFINER search_path, token guard and audit-log deny-all checks.
- `scripts/verify-local-ci.sh` — adds test #46 after public booking surface test #45.
- `.github/workflows/schema-drift.yml` — runs existing test #45 and new test #46 in the clean migration replay job.

PR #1228 remains open as a retained audit trail but is explicitly marked superseded; do not merge its stale branch. The integration branch is authoritative.

### Live anonymous table-grant cross-check

A catalog query found residual direct anonymous table privileges on `businesses`, `services`, `appointments` and `user_xp`. This does not establish a data disclosure:
- the RLS policies on `businesses`, `services` and `appointments` call `get_current_staff()`; an anon-role read fails closed with permission denied on that helper and returned no customer rows;
- a read-only anon-role probe returned **zero** visible `user_xp` rows because its policy is bound to `auth.uid()`.

These grants are still unnecessary attack surface. The pending public-booking lockdown migration revokes them and preserves authenticated owner-scoped behavior. Do not treat current fail-closed RLS as a reason to leave excess anon grants in place.

### Exact-head workflow state

The following workflow runs have been created for exact head `226ab317b1177d741c88f7ecf7269cd78fc39b42`:
- Schema Drift Check — `52774377561`
- Operationalization — `52774377652`
- CI — `52774377388`
- Launch Security — `52774377501`
- Free Security Certification — `52774377555`
- Adversarial Security Battery — `52774377457`
- Acquisition Readiness — `52774377424`
- UX Tests — `52774377498`
- CodeQL — `52774377855`

At this register refresh these runs are pending/queued. Prior runs on superseded integration SHAs were cancelled when newer commits arrived. No earlier green status is carried forward to this head.

**Next:** allow the current exact-head workflow set to complete without another integration push; inspect migration-test #45/#46 results and Operationalization diff; fix only the reported current-head defects; then independently review the pending public-booking migration before any production authorization.


---

## 20. Supabase Auth hardening — Free-plan constraint confirmed

Read-only Supabase Security Advisor at 2026-12-30 14:54 reports:
- `auth_leaked_password_protection` — WARN, disabled.
- `rls_enabled_no_policy` — INFO for `public.security_audit_log`; intentional deny-all posture, no client grants.
- 14 anon-executable SECURITY DEFINER functions and 323 authenticated-executable SECURITY DEFINER functions; these require intent-aware review, not blanket revocation.

The canonical project belongs to organization `htefgnfcokpnhwgjqazc`, whose subscription is **Free**. Current Supabase password-security documentation says built-in HaveIBeenPwned leaked-password protection is available on Pro and above. Therefore this is not a switch we can enable under the present plan. No paid upgrade was requested or performed.

Do not replace this with a browser-only password check and call it secure: direct Auth API requests could bypass it. The before-user-created hook does not receive the plaintext password, so it cannot perform an equivalent HIBP check either.

**Action:** verify the settings that are available on the current plan (minimum password length/complexity, Auth rate limits, CAPTCHA/Turnstile and relevant hooks) through the Supabase Auth dashboard or Management API. The connected Supabase integration exposes project metadata and database operations but not those Auth configuration controls, so no settings were changed. Record native leaked-password protection as an explicit residual risk, and revisit only when paid customer revenue justifies Supabase Pro or a genuinely server-enforced alternative is designed and tested.

**Status:** GAP CONFIRMED; plan constraint VERIFIED; no upgrade/config change; P1 hardening follow-up.


---

## 17. Follow-on implementation reconciliation — 2026-12-30, 15:12 WAT

**Current integration PR:** #1164  
**Current integration SHA inspected:** `6866ec47026e2c0378aff0716452131c15dfbff4`  
**Previous diagnostic SHA:** `c101912e5a7f7f862bac64585211c4bd07b0e5c6`  
**Delta:** 31 commits ahead, 0 behind. The earlier diagnostic is historical evidence for its SHA only; do not carry its failure labels forward without rechecking.

### ACCR-03 — generated-manifest remediation is present in current integration tree, awaiting execution evidence

The current integration tree has modified both previously implicated generated artifacts:
- `supabase/constitution/rpc-manifest.json`
- `supabase/contract/production_contract.json`

The current production contract and RPC manifest both identify `control_plane_set_riverways_admin` as defined in the final-order platform-operator MFA migration. Their corresponding metadata is aligned when inspected. The current contract generator is `scripts/generate_contract_manifest.py`; the Supabase constitution generator is `scripts/generate_supabase_manifests.py`. The latter derives the RPC manifest from the production contract. The governing constitution explicitly requires deterministic regeneration and an empty diff.

**Status correction:** the original generated-artifact mismatch appears remediated in source on the current integration branch. It is **IMPLEMENTED / SOURCE-ALIGNED**, but not VERIFIED: the current SHA has no associated Actions workflow runs returned by the commit-workflow lookup. Do not mark ACCR-03 closed until both canonical generators execute on the current exact head and produce no diff, and both Operationalization and Schema Drift pass on that same SHA.

### ACCR-23 — historical secret scanner has continued remediation, not yet certified

The current integration tree includes further changes to `scripts/security_launch_audit.py` and `tests/security/test_historical_secret_scan.py`, including line-scoped historical false-positive classification and negative-control tests. This is a meaningful remediation direction. However, because no Actions run is currently associated with SHA `6866ec47026e2c0378aff0716452131c15dfbff4`, neither the scanner's updated result nor its negative-control behaviour is certified here.

**Required closure:** run the historical scan against the complete reachable history; enumerate and review every remaining fingerprint; prove no active credential exposure; verify current-tree scan and test negative controls; preserve the scanner's ability to fail on a genuine credential in application source. If a credential was ever genuinely exposed, require provider-side rotation evidence. Never suppress the entire history check or convert incomplete history into PASS.

### Current exact-head pipeline and deployment truth

- GitHub combined status for `6866ec47026e2c0378aff0716452131c15dfbff4` currently exposes only the Vercel status, which is **failure** with the Free-plan build-rate-limit target.
- The Actions lookup returned no workflow runs for this SHA (neither `pull_request` nor `push` event). This is **missing verification evidence**, not a pass and not proof that all workflows failed.
- PR #1164 remains open and draft; GitHub reports mergeable. Do not interpret mergeable as release-ready.
- Do not pay to upgrade Vercel, bypass the quota, merge to production, or alter production configuration as a workaround.

### Next controlled actions

1. Determine why required Actions checks are not being attached to the latest integration PR head; restore/re-trigger the normal PR verification path without changing production.
2. On the exact resulting head, run both canonical generators and confirm a clean diff; rerun Operationalization and Schema Drift.
3. Run the current historical-secret scanner and its negative-control test suite on full history; reconcile all remaining matches individually.
4. Continue the independent RLS/tenant authorization and mobile minimum-API compatibility reviews.
5. Keep PR #1164 draft until all required CI, security, schema, acquisition and Preview evidence is green on a stable SHA.

**No production actions were performed.** No merge, deployment, migration, payment, customer-data mutation, DNS change, secret disclosure or paid-plan change occurred. ACCR-03 and ACCR-23 remain open pending exact-head execution evidence.


---

## 18. P0 pricing governance — candidate PR #1230

**Priority:** P0 — pre-Ads commercial correctness  
**Candidate:** [PR #1230](https://github.com/River-Ways/fabric/pull/1230), branch `fix/authoritative-pricing-fx-governance-20261230-r4`  
**Base:** integration `6434479d3d516fb01ef78f5ea32196158b40dc26`  
**Current candidate head at register update:** `c6b822106fb05262eb6e98668ab72d03cb693bf8`  
**State:** draft; GitHub reports mergeable. Exact-head CI is pending/running; do not infer certification.

### Confirmed source discrepancy

- USD founding catalogue: Starter $19 / $190 annual; Team $59 / $590; Business $149 / $1,490; Pro $299 / $2,990; Scale $699 / $6,990.
- USD future catalogue: Starter $27 / $270 annual; Team $83 / $830; Business $209 / $2,090; Pro $419 / $4,190; Scale $979 / $9,790.
- Legacy NGN founding/future seed values do not follow the approved conversion.
- `plan_price_cents` had hard-coded NGN fallbacks; `plan_price_usd_cents` did not share effective founding/future selection.
- Paystack plan sync read legacy price columns and omitted VAT although checkout compares provider-plan amount with VAT-inclusive total.
- Paddle compared Paddle major-unit amount directly to USD cents (unit mismatch) and independently selected effective catalogue columns.

### Implemented in PR #1230

- Centrally governed `pricing_fx_policy` seeded at ₦1,500/USD and append-only `pricing_fx_policy_events`.
- Shared `avenize_plan_price_minor_units(plan, cycle, currency)` resolver selects founding/future USD values and derives NGN kobo.
- Re-routes the existing NGN/USD price RPCs and public pricing catalogue through the shared resolver.
- Paystack plan sync now consumes canonical prices and applies the same 7.5% NGN VAT as checkout; USD has no NGN VAT.
- Paddle checkout now consumes canonical USD cents and normalizes Paddle major units to cents before comparison.
- Database regression covers founding/future selection, starter FX amounts, public catalogue parity and VAT separation.
- Regression is wired into both database CI lanes.
- No provider calls, provider-plan writes, deployment, production data change, existing subscription rewrite, invoice/quote rewrite, or live pricing activation.

### Expected conversion values

| Plan | USD founding monthly | NGN founding monthly | USD founding annual | NGN founding annual |
|---|---:|---:|---:|---:|
| Starter | $19 | ₦28,500 | $190 | ₦285,000 |
| Team | $59 | ₦88,500 | $590 | ₦885,000 |
| Business | $149 | ₦223,500 | $1,490 | ₦2,235,000 |
| Pro | $299 | ₦448,500 | $2,990 | ₦4,485,000 |
| Scale | $699 | ₦1,048,500 | $6,990 | ₦10,485,000 |

Annual and monthly figures are catalogue prices before applicable tax. Currency minor units are USD cents and NGN kobo.

### Exact-head verification findings to date

- Avenize Brand Constitution: PASS on prior candidate head; re-run required for current head.
- Pricing Constitution: PASS on initial candidate head.
- Initial database regression execution failed at the public-catalogue parity assertion. The assertion has been amended to emit the complete catalogue payload for diagnosis; rerun pending.
- Python Security and Manifest Tests exposed two existing historical-secret scanner fixture assertion failures in the base integration source (not caused by pricing files): test lines 550 and 769. The allowlist fixture's exact blob/line/text contract is inconsistent. Track under ACCR-23 and fix in a separate security-focused change; do not suppress the scanner or mix unrelated changes into the pricing PR.
- Schema Drift, contract-manifest regeneration, edge-function type checks and complete migration replay remain pending on the current candidate SHA.

### Required closure

1. Diagnose and pass the public-catalogue regression.
2. Run all database migration and regression suites on the exact candidate head.
3. Regenerate production contract and all Supabase manifests using the canonical generators; require a clean diff.
4. Run edge-function type checks and full frontend/unit suite.
5. Audit every remaining subscription renewal, payment reconcile, invoice/quote and tax path; verify existing customer price-lock snapshots remain immutable.
6. Independently review policy-change permissions, append-only event integrity, integer bounds, VAT treatment and Paystack/Paddle unit contracts.
7. Keep draft until exact-head checks pass; production price activation requires a separate release plan and customer-impact review.

**Status:** IMPLEMENTED IN DRAFT; one database regression currently failed and is being diagnosed; not verified, independently validated, certified, merged or released.

## 19. Independent pre-existing security test blocker

**Priority:** P0 security verification blocker; separate from pricing PR #1230.  
**Evidence:** CI run `52813067192`, job `Python Security and Manifest Tests`, failed two tests:
- `test_exact_historical_aws_scanner_fixtures_are_blob_scoped` at `tests/security/test_historical_secret_scan.py:550`.
- `test_historical_scanner_negative_controls_are_path_scoped` at `tests/security/test_historical_secret_scan.py:769`.

Both failures are `_is_known_historical_blob_fixture(...)` returning false because exact immutable blob SHA / line number / fixture text no longer match the test's expected tuple. This is a scanner-test integrity issue, not grounds to widen or disable the historical-secret allowlist. Fix in a separate narrow PR after verifying the exact historical blob content and retaining cross-path/modified-line negative controls.

**Status:** BASE-INTEGRATION TEST FAILURE CONFIRMED; remediation not yet implemented or certified.


---

## 20. Database/security CI blockers — separate narrow fixes

These are pre-existing integration/test blockers discovered while running the pricing candidate. They are kept in separate draft PRs rather than hidden in PR #1230.

### PR #1231 — authenticated currency helper ACL closure

[PR #1231](https://github.com/River-Ways/fabric/pull/1231)  
Branch: `fix/anon-currency-helper-acl-20261230`  
Head: `6e82b85fc3224bc2befea97e9374b9b2f51dc0cc`

- Clean migration suite showed anonymous users retained default PUBLIC EXECUTE on `public.convert_currency(numeric,text,text)`; test 45 also requires `public.get_exchange_rate(text,text)` to have no PUBLIC/anon EXECUTE and an empty search_path.
- Adds final-order definitions with `SET search_path = ''`, fully qualified table/function references, and grants only to authenticated/service_role.
- No exchange-rate values, customer money or production records are changed.
- Initial exact-head CI could not reach test 45 because test 21 itself contains a SQL quoting defect; that defect is addressed separately by PR #1233.
- **Status:** implemented; verification blocked on test 21 repair and rerun.

### PR #1232 — historical-secret scanner fixture integrity

[PR #1232](https://github.com/River-Ways/fabric/pull/1232)  
Branch: `fix/historical-secret-fixture-contract-20261230`  
Head: `899cc1907df878629a54e696fd8d351cb557e66e`

- Inspected the immutable Git blobs directly and corrected two mismatched fixture contracts: scanner line 73 vs line 68, and the exact comma placement in historical Paystack environment-reference literals.
- Added exact path/blob/line/text assertion for the escaped line; kept wrong-path and modified-line negative controls.
- **Exact-head evidence:** Python Security and Manifest Tests PASS; Type Check, Lint, Schema Drift Check, UI Contract, Design Constitution and other completed CI jobs pass. UX, migration replay and unit suites were still running at last poll.
- **Status:** targeted security tests verified; full exact-head CI not yet complete.

### PR #1233 — atomic settlement database test quoting

[PR #1233](https://github.com/River-Ways/fabric/pull/1233)  
Branch: `fix/settlement-contract-test-quote-20261230`  
Head: `40f3f57b71b4b8e37a9c1cdb3b9e73fe7da426a0`

- Test 21 used a double-quoted SQL string, interpreted as an identifier, and failed before later database security tests ran.
- Corrects the assertion to a properly escaped SQL string literal; no production settlement function or data changed.
- **Status:** implemented; exact-head CI running. The branch still lacks PR #1231's currency ACL closure, so test 45 is expected to remain a separate blocker until that migration is integrated.

### Combined dependency order

1. Fix the test harness assertion (#1233) so clean replay reaches later database tests.
2. Apply the currency helper ACL/search-path closure (#1231) and verify test 45.
3. Verify scanner fixture correction (#1232) on exact head.
4. Re-run the full pricing candidate (#1230) after those blockers are integrated; do not merge a candidate on partial or stale green checks.

**No production deployment, provider plan creation, live pricing change, or customer-data mutation occurred.**

## 21. PR #1230 pricing candidate — latest status update

Candidate: [PR #1230](https://github.com/River-Ways/fabric/pull/1230)  
Latest head at this update: `bd96b7c514b6977b2130fef9fb46b2b629dd1a1b`

Additional corrections after the initial draft:
- Final-order catalogue migration now uses a 180-character `z` prefix (228-character filename), safely after the existing 175-character migration closures and below Git's filename limit. It reasserts `get_pricing_tiers()` after legacy search-path hardening.
- Restricts FX policy table writes to service_role; audit events are read-only to service_role and append-only through the SECURITY DEFINER trigger.
- Corrects all five offline NGN fallback prices to the approved USD × 1,500 values.
- Updates frontend pricing constitution logic to derive NGN fallback expectations from the authoritative USD catalogue and approved FX policy instead of comparing against the obsolete NGN seed.
- Corrects Premium VAT rounding to kobo before display; adds a 50-kobo regression.
- Corrects two stale pricing-engine test expectations.

### Exact-head evidence from the preceding candidate

- Pricing Constitution: PASS.
- Contract Manifest: PASS after regenerated contract/schema/RPC/trigger/policy manifests.
- Schema Drift: PASS.
- Governance: PASS.
- Dead UI: PASS.
- Design Constitution: PASS.
- Shadowed Columns: PASS.
- Avenize Brand Constitution: PASS.
- Launch Performance: PASS.
- Cloudflare PR Preview: PASS.
- Database pricing regression test 19 executed without error; the run then stopped at test 45 due the separate anonymous currency-helper ACL issue tracked in PR #1231.
- Unit tests had two stale expected NGN values; corrected in the latest head. Re-run pending.
- Python Security and Manifest Tests had the historical fixture failures now targeted by PR #1232. Re-run pending.
- Current latest-head CI and Schema Drift workflows were queued/in progress at last poll.

**Status:** pricing implementation substantially complete in draft; source/constitution/manifest checks verified; full exact-head CI and integrated database suite still required. Not merged, certified or released.


---

## 22. 30 December late-session implementation delta — CI blockers and pricing candidate

**Control rule:** this section is the latest delta and supersedes stale PR numbers, heads, and status statements in sections 18–21 where they conflict. Draft PRs remain unmerged until the current exact head is green and independently reviewed.

### PR #1230 — authoritative pricing / FX governance

- Latest observed candidate head: `e6c27ac4cb4744539b2e209cbfbae07d9c64bf0f`; draft; GitHub reports non-mergeable at the latest poll.
- Implementation remains as described in section 18/21: governed ₦1,500/USD policy; USD-first founding/future price resolver; canonical NGN kobo/USD cents RPCs and public catalogue; Paystack plan-sync VAT parity; Paddle cents/major-unit normalization; frontend offline fallbacks and VAT rounding corrections; database regression.
- Two clean-replay blockers were isolated and corrected on the pricing candidate branch: (1) test 21's nested double-quoted assertion is now a dollar-quoted `strpos` check; (2) test 48's optional `get_public_country_options()` check now uses a separate guarded PL/pgSQL statement instead of an SQL `AND` expression that may evaluate a missing function. Commits: `9eadccb819322bffdfddd368ae35dbf8aa5d6592`, `e6c27ac4cb4744539b2e209cbfbae07d9c64bf0f`.
- Earlier exact-head runs still show Python Security and Manifest Tests failing on the independent historical-secret fixture tests, and Migrations Apply Clean failing at test 21 / test 48 before these latest candidate corrections. No successful rerun is yet evidenced for `e6c27ac4...`.
- **Status:** implemented in draft; latest corrections awaiting exact-head CI. Not verified end-to-end, independently validated, certified, merged, or released. No provider plans, live prices, customer subscriptions, invoices, quotes, or production records were changed.

### PR #1236 — atomic provider settlement test quoting

- URL: https://github.com/River-Ways/fabric/pull/1236
- Branch: `fix/atomic-settlement-contract-assertion-20261230`; head `5295dfd582811798da49aa5d6b90e4a86d61fa1c`; draft; mergeable at latest poll.
- Fixes test 21 only: replaces a double-quoted SQL identifier with dollar-quoted `strpos` while preserving the exact required `jsonb_typeof(p_provider_metadata) IS DISTINCT FROM 'object'` assertion. No payment implementation or data changed.
- CI was queued/in progress at the latest poll; no pass claim.

### PR #1232 — historical-secret scanner fixture integrity

- URL: https://github.com/River-Ways/fabric/pull/1232
- Branch: `fix/historical-secret-fixture-contract-20261230`; latest head `813272b76b6cc7ccb83a5e486ced68c8837e9fff`; draft; GitHub reports non-mergeable at latest poll.
- Exact immutable blob fixtures were inspected. Corrections now remove erroneous indentation from the escaped scanner line, align the historical Paystack fixture literals, and retain the legacy script blob fixture as an exact blob/path/line/text assertion. The broader false-positive matcher remains narrowly scoped to the historical test file; no new broad suppression was introduced.
- Earlier run at head `899cc190...` failed two exact-fixture assertions; latest corrections are not yet accompanied by a new exact-head Actions run. Do not mark the scanner fix verified until Python Security and Manifest Tests pass and negative controls remain green.

### PR #1231 — authenticated currency helper ACL closure

- Branch: `fix/anon-currency-helper-acl-20261230`; latest known head `0342de5448a74f5146101f3734284f11613c5a2e`; draft; non-mergeable at latest poll.
- Implements final-order `search_path = ''` definitions for `convert_currency` and `get_exchange_rate`, revokes PUBLIC/anon execution and grants only authenticated/service_role. Schema/contract manifests were updated. Earlier CI stopped at unrelated test 21/test 48 blockers; rerun required after those test fixes are on the candidate base.

### Additional clean-replay correction

- The current integration branch now contains a nested guard for optional `get_public_country_options()` in `tests/database/48_public_definer_rpc_search_path.sql` (file content SHA `7fa1cf7ba954dd2d33245ad5e81012a1600e9848`). This avoids evaluating the optional function inside the same SQL boolean expression that checks its existence. Verify this on the current integration exact-head migration suite; source presence alone is not certification.

### Current execution order

1. Re-run PR #1230's complete clean migration replay and all exact-head CI after the test 21/test 48 corrections.
2. Re-run PR #1232's Python Security and Manifest Tests on its latest head; preserve strict blob/path/line/text and negative-control behaviour.
3. Re-run PR #1231's schema/ACL tests once the clean-replay blockers are cleared.
4. Compare all candidate branches against the current integration tip; reconcile narrowly and preserve existing PR history. Do not merge any draft solely because an individual gate passed.
5. Only after integrated CI is green, complete the pricing renewal/price-lock/quote/invoice/tax consumer audit and obtain independent commercial/security review before any production price activation.

**No production deployment, production migration, customer-data mutation, payment/provider action, DNS change, secret disclosure, or paid infrastructure upgrade was performed.**


---

## 23. Portal bearer-token minimum-length guard — PR #1237

**Priority:** P0 security / pre-Ads.  
**URL:** https://github.com/River-Ways/fabric/pull/1237  
**Branch:** `fix/portal-token-minimum-length-guard-20261230`  
**Head:** `beb4bbd89a2ab22f5bd2d929a124599e9249dcaa`  
**State:** draft; mergeable at latest poll; CI queued/in progress.

- Current integration's security inventory reported `accept_portal_invitation(text)` and `verify_portal_session(text)` as missing the required minimum 32-character bearer-token guard.
- Adds a final-order migration rejecting null/short tokens before lookups or writes; preserves exact token comparison, existing invitation/session state semantics, and reviewed anon/authenticated access.
- Pins empty search_path, fully qualifies relations, and adds null/short-token regression coverage.
- Updates production contract and RPC manifest provenance.
- **Status:** implemented in draft; exact-head clean migration replay and security inventory pending. No portal data or valid tokens were used or changed.

## 24. Event bus search-path failure — PR #1238

**Priority:** P0 reliability / tenant data integrity / pre-Ads.  
**URL:** https://github.com/River-Ways/fabric/pull/1238  
**Branch:** `fix/event-bus-search-path-closure-20261230`  
**Head:** `3f8362433054884969da6a86f51fac88007449ed`  
**State:** draft; mergeability and exact-head CI pending.

### Evidence
- Integration head `fcdc42c90d8d97e2c1433c75b6f52906a598a2e4` completed migration-test with a failure in `tests/database/04_rls_attack_suite.sql`: `relation "business_events" does not exist`.
- The stack/query shows the canonical `emit_business_event` path resolving the event table unqualified. It is invoked through SECURITY DEFINER trigger paths where a caller's restricted/empty search_path can be inherited by nested functions.

### Implemented
- Re-defines `emit_business_event`, `process_business_event`, and `handler_update_entity_freshness` with empty search_path and schema-qualified event/handler/freshness relations.
- Schema-qualifies dynamic handler dispatch to `public`.
- Preserves existing membership checks, idempotency hash, event payload, dispatch ordering and error-recording behaviour.
- Adds a database contract test and updates production/RPC manifest provenance.

**Status:** implemented in draft; not yet verified. Acceptance requires test 04, new test 50, clean replay, full database suite and exact-head CI. No event rows or customer state changed.

## 25. Current integration exact-head security signal

- Latest observed integration candidate at the time of this update: `fcdc42c90d8d97e2c1433c75b6f52906a598a2e4`.
- CI's Python Security and Manifest Tests: PASS; Type Check: PASS; Agent Harness: PASS; Unit Tests were still running at last poll.
- Schema Drift's `contract-manifest`, `schema-drift`, `dead-ui`, `pricing-constitution`, `design-constitution`, and `shadowed-columns`: PASS; `migration-test`: FAIL.
- Failure from `tests/database/46_public_security_definer_inventory.sql`: `accept_portal_invitation` and `verify_portal_session` lacked the minimum token-length guard. PR #1237 addresses this.
- Event bus runtime failure from the preceding candidate is tracked separately in PR #1238.
- The earlier optional-country-options test guard is now present on integration as a nested PL/pgSQL check; do not conflate that resolved source issue with the remaining test 46 inventory failure.

**Current critical execution order:** (1) PR #1237 portal-token guard; (2) PR #1238 event-bus search-path closure; (3) PR #1236 settlement-test assertion repair; (4) PR #1231 currency-helper ACL closure; (5) PR #1232 historical-secret fixture integrity; (6) rerun PR #1230 pricing candidate against the reconciled integration base. Reconcile candidate branches narrowly; no blind merge/rebase. All remain unmerged and uncertified until exact-head gates pass.
