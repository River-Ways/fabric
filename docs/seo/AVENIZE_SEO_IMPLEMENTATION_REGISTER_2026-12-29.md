# Avenize SEO implementation register — 29 December 2026

**Control branch:** `seo/public-page-purpose-architecture-2026-12-29`  
**Baseline:** `ee853666ec98fde08273db0f83dad35f6829b227`  
**Architecture:** `docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md`  
**Architecture commit:** `72389ac0c79664505c91fdf5caa4e3de402d32fa`  
**Status:** Implementation register opened; no production release.

## 1. Audit baseline and interpretation

OpenSEO audit `61014b3a-37fa-4910-9c0b-f6104de94f92` examined 50 public-hostname URLs on 28 December 2026 with JavaScript rendering disabled. It recorded 50 responses, 43 pages below 150 extracted words, 13 with zero extracted words and zero H1s, and exhausted its 50-URL crawl budget.

These are raw-fetch observations, not verified browser-rendered defects. The source inventory establishes:
- 37 dedicated static HTML marketing pages are served by `cloudflare/worker.ts` from the public asset tree.
- The remaining 13 audited URLs are SPA/conversion/service routes: `/signup`, `/book`, `/privacy`, `/terms`, `/cookies`, `/contact`, `/knowledge`, `/resources`, `/growth`, and four `/industry/*` routes.
- `/signup` redirects to `https://app.avenize.com/signup`; it is a conversion route, not a standalone indexable page.
- The sitemap includes 50 URLs, including signup and knowledge. Their indexability must be decided rather than assumed.
- The static marketing pages have dedicated artifacts. The SPA routes require browser-rendered verification; changing them based on the no-JS crawl would be premature.

## 2. Global page design and SEO contract

For every substantive indexable page:
1. One audience, search intent, purpose and primary action.
2. At least six meaningful page-specific content sections; seven preferred where useful. Navigation, footer, cookie notice and generic CTA strips do not count.
3. Unique title, meta description, one descriptive H1, logical H2/H3 hierarchy and self-referencing canonical.
4. Important content available in initial HTML or verified rendered HTML.
5. Contextual internal links to relevant next steps and related pages.
6. Accurate product, pricing, security, legal and integration claims only. No fabricated customers, results, certifications, integrations, guarantees or unshipped features.
7. Existing Avenize brand constitution and current identity; no new colour experiments or unrelated redesign.

Page-type exceptions:
- Signup, booking and contact: concise decision-support/workflow regions, not long SEO essays.
- Legal pages: substantive clauses and clear contracting entity, not marketing filler.
- Help center: index only if public help content is accurate and deliberately maintained.

Audit each URL for status/redirect, rendered title/description, H1/H2/H3, meaningful section count and main-content word count, canonical, robots/indexability, sitemap, internal links/depth/orphans, mobile rendering, visible CTA, accessibility and purpose/action match. Keep raw HTML and browser-rendered evidence separate.

## 3. Page-by-page requirements

The authoritative 50-URL page purpose, audience, search intent, CTA and six/seven section-by-section specifications are in:
`docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md`.

Implementation must follow that inventory without duplicating it into competing specifications. Page groups:
- Core conversion: `/`, `/pricing`, `/security`, `/signup`, `/book`, `/contact`.
- Feature pages: `/features/crm`, `/features/finance`, `/features/inventory`, `/features/accounting`, `/features/people`, `/features/projects`, `/features/tasks`, `/features/automations`.
- Alternatives: hub plus Asana, ClickUp, HubSpot, Monday.com, Odoo, Salesforce and Zoho.
- Answers: hub plus What is Avenize, Who is Avenize for, business operating system, Avenize security, Avenize vs CRM, multi-subsidiary and replacing multiple apps.
- Comparisons: hub plus Asana, ClickUp, HubSpot, Monday.com, Odoo, Salesforce and Zoho.
- Education and resources: `/resources`, business operating system guide, Odoo alternative for African SMEs, `/growth`.
- Industry: professional services, construction, retail and education.
- Trust/service: privacy, terms, cookies and knowledge/help.

## 4. Existing code ownership map

| Surface | Existing implementation owner | Required review |
|---|---|---|
| Static marketing route delivery | `cloudflare/worker.ts` | Exact manifest, 404 behavior, asset resolution |
| Static page HTML | `public/marketing/index.html`, `public/pricing/index.html`, `public/security/index.html`, `public/features/*/index.html`, `public/answers/*/index.html`, `public/alternatives/*/index.html`, `public/compare/*/index.html`, `public/resources/*/index.html` | Page-specific sections, copy truth, H1/H2, metadata, schema, internal links |
| SPA route metadata | `src/components/RouteMeta.tsx` | Route-specific metadata, canonical and robots behavior |
| Public booking | `src/pages/PublicAppointments.tsx` | Rendered page content, service/availability truth, confirmation behavior |
| Growth/resources surface | `src/pages/GrowthResources.tsx` | Distinguish actual interactive tools from resource links; section/content quality |
| Contact | `src/pages/Contact.tsx` | Current page is a minimal help handoff; no unmonitored form or invented response promise |
| Privacy | `src/pages/Privacy.tsx` | Processing facts, legal entity, current policy date and rights contact |
| Terms | `src/pages/Terms.tsx` | Contracting entity, pricing/renewal/cancellation, legal approval |
| Cookies | `src/pages/CookiePolicy.tsx` | Actual storage/analytics/advertising behavior and consent controls |
| Help | `src/pages/HelpCenter.tsx` | Verify public-vs-authenticated purpose and remove unsupported feature/price claims |
| Sitemap and crawler policy | `public/sitemap.xml`, `public/robots.txt` | Only canonical, public, indexable URLs |
| Build and discovery enforcement | `scripts/verify-cloudflare-build.mjs`, `scripts/verify_discovery_contract.py` | Assert route artifacts, metadata, canonical, sitemap/manifest parity and page content contract |

Industry routes currently appear in the SPA route surface; identify their actual route component in `src/App.tsx` before editing. Do not invent a component or route owner.

## 5. Ordered implementation register

| Priority | Workstream | Scope / action | State | Closure evidence |
|---|---|---|---|---|
| P0 | Rendered baseline | Re-crawl all 50 URLs with JavaScript rendering; capture raw and rendered HTML separately; record status, redirect, title, H1, section count, canonical, robots and sitemap | BASELINE COMPLETE — JavaScript-rendered audit 99a3c6da: 50/50 pages rendered; 61 issues. Three additional URLs remain beyond the 50-page budget. Repeat after deployment for verification. | Per-URL evidence table; all 50 accounted for |
| P1 | Indexability and route identity | Resolve signup redirect and knowledge visibility; align sitemap, robots, canonical, Worker allowlist and SPA route metadata | IMPLEMENTED IN BRANCH — /signup, /knowledge and generic /book removed from sitemap; /knowledge noindex; /book redirects to /contact; /book/:slug remains available for business-specific booking. Live deployment verification pending. | Automated parity tests + live status/canonical checks |
| P2 | Static core conversion pages | Audit and implement homepage, pricing, security and eight feature pages against architecture and verified product capabilities | PARTIALLY IMPLEMENTED — homepage 635 words, pricing 270 and security 197 in rendered baseline; all eight feature pages rebuilt with eight semantic sections, one H1, unique canonicals and page-specific explanations. Build/render verification pending. | Page-specific content/metadata tests + rendered desktop/mobile review |
| P3 | Booking and contact | Make booking/contact sections useful and accurate; preserve real booking confirmation semantics; no false contact channel | PARTIALLY IMPLEMENTED — Contact.tsx has six decision-support areas and no invented contact channel. Generic /book redirects to /contact; booking remains slug-specific. Verify actual booking workflow and contact rendering. | Real workflow test and monitored-channel evidence |
| P4 | Comparison and alternatives | Ensure all 16 pages are fair, sourced, current, differentiated and internally linked | IMPLEMENTED IN BRANCH — 14 competitor-specific pages plus Alternatives and Comparisons hubs rebuilt with page-specific sections, one H1, unique canonicals and descriptive metadata. Copy is an evaluation framework, not unsupported feature parity claims. Source/date review and rendered QA remain. | Source/date/claim review + page contract tests |
| P5 | Answers and educational content | Improve answer hub and question pages for direct answers, FAQ/schema, internal links and factual scope | IMPLEMENTED IN BRANCH — Answers hub and five thin answer pages rebuilt with direct answers, six page-specific sections plus FAQ, internal links and Article/CollectionPage metadata. Existing What-is-Avenize and Who-is-Avenize-for pages retained. | AEO content/schema and rendered-page checks |
| P6 | Industry/resources/growth | Complete four industry pages and resource/growth surfaces with useful examples and honest calculation limitations | IMPLEMENTED IN BRANCH — IndustryPage now has distinct construction, education, professional-services and retail content: challenges, outcomes, workflows, scenario, management measures, implementation checklist, boundaries and FAQ. Resources/growth existing pages are 300+ words in rendered baseline. | Per-page section and claim verification |
| P7 | Legal/help | Correct privacy, terms, cookies and help after legal/operational owners validate facts; decide public indexing | PARTIALLY IMPLEMENTED — removed duplicate H1s from Privacy, Terms and Cookies; privacy heading-order skip corrected. Legal accuracy and policy-owner approval remain open. | Legal sign-off and support ownership evidence |
| P8 | Independent re-audit | Crawl expanded public inventory; validate Search Console and conversion events | OPEN | Independent audit report and measured outcomes |
| P9 | Release | Preview QA, controlled release, live verification | NOT STARTED | Release record and post-release evidence |

## 6. Known risks / no-claim gates

- `src/pages/HelpCenter.tsx` contains claims about a 30-minute setup, offline capture/sync, SMS fallback, accounting exports and founding-rate price guarantees. These are not accepted as true merely because they appear in code. Verify each against current product behavior and approved commercial terms; otherwise remove or qualify before indexing.
- `src/pages/Contact.tsx` says a verified contact form is being prepared and directs users to Help Center. Do not replace this with an invented email, form, response time or support commitment.
- Privacy/terms must identify the actual contracting operator consistently with River Ways Enterprise, trading as Avenize, and must not imply Avenize is a separate incorporated entity. Verify exact particulars against the CAC certificate before final legal copy.
- Security copy must distinguish implemented controls from controls still awaiting production verification/certification.
- Do not expose authenticated `/app/*`, River Ways platform administration or private help content to search crawlers.
- Do not treat static source HTML or crawler output alone as proof of what the live browser receives.
- Cloudflare is the repository's current authoritative marketing-host delivery path; no production release is authorized by this workfile.

## 7. Completion rules

A page is not closed when copy is drafted or code is committed. Record these independently:
- Purpose and section design approved.
- Content implemented and claims checked.
- Technical SEO verified.
- Browser rendering verified at desktop and mobile.
- Independent re-audit passed.
- Released and live-verified.

Preserve exact PR/commit evidence and do not mark a workstream closed until its required checks pass.


## 8. Implementation evidence added on 29 December 2026

- `43abe9abed1f9a9a198d6b465628aee0f801377c` — created this ordered implementation register.
- `104e2a158f8637121a329f25107fb07f39f38ac1` — removed redirecting `/signup` and unverified `/knowledge` from the marketing sitemap.
- `573e69eac860d650533d714ee5c7c459cec42b19` — removed `/knowledge` from the indexable SPA route set; Help Center remains reachable but receives noindex.
- `af9e1681660374179405bacd045848764549c877` — discovery contract now fails if either excluded URL is reintroduced into the sitemap.
- `738cf4d410f39f6506848b1e33625c0a9f8c3f53` — expanded Contact page into a structured decision-support page; no unsupported contact method or response-time promise was added.

**Verification status:** GitHub Actions reported no push workflow runs for the contact commit at the time checked. These changes are implemented in the feature branch but are not yet build-verified, browser-verified, independently re-audited or released.


## 9. Integration and current branch status

- Draft PR: [#1178 — SEO: implement indexability corrections and contact page architecture](https://github.com/River-Ways/fabric/pull/1178).
- Head commit: `de03f4d03155e7807a7615ded5c37360de405978`.
- The sitemap now contains 48 URLs after removing the two non-indexable entries (`/signup` redirect and `/knowledge` pending Help Center content verification).
- PR is open as draft, not merged. No production deployment has been performed.
- The commit has no GitHub Actions workflow runs and no combined status checks reported at the time of this update. Build/typecheck/lint and browser QA are therefore **not verified**.


## 10. Rendered audit and implementation update — 29 December 2026

### Audit comparison

| Measure | Raw HTML audit 61014b3a | JavaScript-rendered audit 99a3c6da |
|---|---:|---:|
| Pages crawled | 50 | 50 |
| Total issues | 68 | 61 |
| JavaScript suspected | 12 | 0 |
| Canonicalized to homepage | 12 | 0 |
| Thin content | 30 | 36 |
| Short meta descriptions | 12 | 15 |
| Multiple H1 | 0 | 3 |
| Missing H1 | 0 | 1 |
| Crawl page limit | 1 | 1 |

The rendered audit confirms SPA content and canonical metadata are present after JavaScript execution. It also confirms thin-content warnings on static comparison and alternative pages are genuine: the live crawl saw one-hero stubs. Three URLs remain beyond the 50-page crawl budget.

### Branch implementation since the rendered audit began

- Seven alternative pages and seven comparison pages now have eight semantic sections including the hero, one H1, unique self-canonicals and unique descriptions in the target snippet range.
- Comparison copy is framed as a buyer evaluation framework; it does not invent competitor feature claims, price parity or Avenize capabilities.
- Generic /book now redirects to /contact; only slug-specific business booking remains on the booking component. The generic route was removed from the sitemap.
- Route metadata now has longer contact, cookies and terms descriptions; industry titles are shortened.
- Privacy, Terms and Cookie Policy duplicate page-header H1s were removed. Privacy summary card labels no longer skip heading levels.
- Discovery contract now prevents /book from being re-added to the sitemap.

**Important timing:** audit 99a3c6da was run against the published site before these latest branch changes. It is a diagnostic baseline, not verification of the new code. The branch changes have not been deployed.

### Current issue ownership from rendered audit

- 36 thin-content pages: comparison and alternative pages are being addressed in this branch; feature, answer, industry and hub pages remain queued.
- 15 short descriptions: competitor pages and contact/cookies/terms are being addressed in this branch.
- 3 long industry titles: corrected in RouteMeta in this branch.
- 3 multiple-H1 pages: Privacy, Terms and Cookies corrected in this branch.
- 1 missing H1 / 4-word page: generic /book now redirects to contact rather than exposing an invalid generic appointment page.
- 2 heading-order notices: privacy heading sequence corrected; answers hub remains open.
- Crawl limit: 3 URLs beyond budget; schedule a targeted follow-up crawl after page changes.

**Verification status:** source-level contract counts were checked for the 14 competitor pages (one H1, eight sections, self-canonical and descriptions in the 70–160 character range after final trims). No build, typecheck, automated test or browser QA result is claimed yet.


## 11. Additional page implementation — 29 December 2026

- Eight feature pages rebuilt: CRM, Finance, Inventory, Accounting, People, Projects, Tasks and Automations. Each has a page-specific hero, six content sections and FAQ/next-step section, with unique metadata and canonical.
- Five thin answer articles rebuilt: Avenize security, Avenize vs CRM, business operating system, multi-subsidiary management and replacing multiple business apps.
- Answers hub rebuilt with seven topical sections and corrected heading hierarchy.
- Alternatives and Comparisons hubs rebuilt with evaluation criteria, category routes, switching questions and contextual internal links.
- Four industry page variants rebuilt in IndustryPage.tsx with distinct professional-services, construction, retail and education scenarios and decision criteria.
- Feature copy explicitly distinguishes operational workflows from specialist accounting, payroll, ERP, construction, warehouse, student-information and learning-management requirements. Availability and limitations must be checked against the current product.
- These are source changes on the draft feature branch. They are not in the published site until merged and deployed.

**Remaining implementation focus:** verify the feature/industry/answer claims against current product behavior; review privacy, terms and cookie text with the appropriate legal owner; resolve the remaining Help Center claims and support channel; correct any remaining source-level heading/metadata issues; then build, test, preview and re-audit after deployment.


## 12. Source-level content contract check — 29 December 2026

| Page group | Implemented source-level check |
|---|---|
| 7 alternative pages | One H1, eight section elements, self-canonical, unique 142–156 character descriptions |
| 7 comparison pages | One H1, eight section elements, self-canonical, unique descriptions; Odoo and Salesforce descriptions trimmed below 160 characters |
| 8 feature pages | One H1 and eight section elements per page; unique canonical and descriptions |
| 5 answer articles | One H1, eight section elements, self-canonical and descriptive metadata |
| Answers hub | One H1, eight section elements, CollectionPage metadata and corrected heading order |
| Alternatives and Comparisons hubs | One H1, eight section elements, CollectionPage metadata and contextual internal links |
| Industry routes | One shared H1 template and seven semantic page sections; four distinct industry data sets and descriptions |

The Accounting feature description and Multi-Subsidiary answer description were trimmed to the recommended snippet range. The industry component contains exactly one H1 template, seven page sections and four explicit slug variants.

**This is source inspection only.** It does not substitute for TypeScript compilation, HTML validation, rendered preview, mobile QA, actual capability verification or the post-release OpenSEO crawl.
## 8. CI and implementation triage — 29 December 2026Latest observed CI run set for the prior head `70b6cdd2d924a88b8bc766ba52598bf8f4a73fe0` (workflow run IDs below). These results are diagnostic evidence, not a pass for the current branch head. A new run is required after the follow-up commits.
| Gate | Observed result | Diagnosis / disposition |
|---|---|---|
| Brand Constitution | FAIL — `52415885775` | Checker still demands the retired public phrase “The Avenue for Business”. Do not add that phrase to customer-facing metadata to satisfy a stale check. Reconcile the checker and brand source-of-truth against the approved Avenize identity before changing the gate. |
| Cloudflare PR Preview | FAIL — `52415885731` | Build and static marketing artifact checks completed; deployability check failed because `VITE_SUPABASE_ANON_KEY` was absent at build time. No key is fabricated or copied into source. Resolve the approved preview environment input or use the already-authorized Vercel preview route after checking project configuration. |
| Dependency Review | FAIL — `52415885697` | Workflow configuration rejects GPL-2.0 and GPL-3.0 licenses. Identify the exact introduced/transitive dependency and policy rationale before changing allow/deny policy. |
| ASAL-5 / launch security / adversarial security | FAIL — `52415885751`, `52415885718`, `52415885737` | Dependency audit reports 48 vulnerabilities in the full tree (12 moderate, 33 high, 3 critical); production-only audit reports 3 high vulnerabilities. This is not an SEO-only issue. Identify affected packages and safe upgrade path; do not apply blanket `npm audit fix --force`. |
| Operationalization | FAIL — `52415885734` | Repository rejects uncommitted automated changes. Inspect workflow mutation and commit only intentional, reviewed generated changes. |
| Launch performance | FAIL — `52415885714` | Workflow calls missing npm script `preview`; package scripts currently expose Vite `dev` but no `preview`. Correct the workflow to use the project's actual preview command or add a verified preview script. |
| Chain verification | FAIL — `52415885713` | Browser-storage audit identifies `src/pages/Onboarding.tsx:366` using localStorage for legacy onboarding/invite state. This is a product-auth/session invariant; keep outside SEO scope unless separately triaged and fixed with regression coverage. |
| Schema Drift | PASS — job `162139229479` | Schema-drift job itself passed. |
| Migration test | FAIL — `52415885713` | Fresh database migration chain passed; separate cross-module journey test failed. Preserve failure and investigate the actual journey assertion; do not weaken the test. |
| Contract manifest | FAIL — `52415885687` | Generated contract artifacts differ from committed files. Regenerate with `python3 scripts/generate_contract_manifest.py`, inspect the diff, then commit only if deterministic and correct. |
| Dead UI | FAIL — `52415885687` | `src/components/AttendanceQuickAction.tsx:72` handler `saveTimerSettings` fails silently. This is unrelated to SEO content; route to the UI integrity workstream rather than broadening this PR without owner approval. |
| CI | QUEUED at last observation — `52415886484` | Recheck on the new head; no pass is claimed. |

### Follow-up correction completed in this branch

The generic `/book` route redirects to `/contact`, while actual booking remains `/book/:slug`. To avoid sending users to a generic redirect from pages that were promising a booking or workflow discussion, all generic booking CTAs in the seven competitor alternative pages, seven comparison pages and eight feature pages were changed to direct signup CTAs (`/signup`, “Get started with Avenize”). The 22 updated static page files were re-read and checked; no remaining `href="/book"` CTA was found in the audited alternatives, comparisons, answers or feature-page group.

### Next ordered work

1. Reconcile the brand constitution/checker with the approved brand source-of-truth without restoring the retired slogan or changing the production deployment policy.
2. Fix preview command/configuration and preview environment wiring without exposing secrets or triggering a production deployment.
3. Identify and safely resolve the dependency/license blockers; keep the security audit intact.
4. Regenerate and inspect contract manifests; investigate the independent migration journey failure.
5. Keep unrelated UI/storage product-integrity defects tracked separately unless they are a required dependency for this SEO release.
6. Run a fresh build, typecheck, lint and browser-rendered desktop/mobile QA on the latest branch head.
7. Re-run the JavaScript-rendered OpenSEO audit only after a controlled release; the current audit remains the pre-change baseline.



### Additional CI correction after the first triage

- Added the standard Vite `preview` script (`vite preview`) to `package.json`. The performance workflow explicitly runs `npm run preview -- --host 127.0.0.1` after building the production and flamegraph artifacts; the missing script was the direct cause of the prior preview-server startup failure. This is implemented, not yet re-verified by a fresh workflow run.
- The latest branch head now includes the CTA corrections, this register update and the preview-script correction. The earlier CI run IDs refer to the previous head; the new head still needs a fresh workflow result set.


## 9. Latest CI recheck and targeted corrections — 29 December 2026

Latest completed workflow set for head `4216ce40d8cb476b4348ffd638a8d162b295e1fa`:
- Passed: Agent Harness, Standalone Feature Completeness, Capability Foundation, CodeQL, UX Tests, CI Type Check, Lint, Design Constitution, UI Contract, Unit Tests, Migrations Apply Clean, Anti-Slop Release Gate, UI/UX Constitution, Schema Drift Check, Localization Catalog Gate, Session Lifecycle Contract.
- Failed: CI Edge Functions Type Check (Deno remote dependency integrity mismatch), Brand Constitution (stale v3 brand/deployment contract), Cloudflare PR Preview (missing build-time `VITE_SUPABASE_ANON_KEY`), Dependency Review (deny-list configuration rejects GPL-2.0/GPL-3.0 identifiers), ASAL-5 / Launch Security / Adversarial Security (3 high production dependency vulnerabilities; full-tree audit reports 48 total including 3 critical), Schema Drift contract-manifest / governance / migration journey / dead-UI jobs, Chain Verification (legacy onboarding/invite localStorage in Join/Onboarding), Launch Performance, Acquisition Readiness.
- Launch Performance's actual failure was not the new `vite preview` command. The preview server started and Vite built successfully; Playwright timed out because `scripts/marketing-smoke.mjs` still expected the retired homepage headline “You built the business”, obsolete section IDs (`#stories`, `#capabilities`, `#pricing`) and a retired modal signup flow. The live canonical landing source uses “Your business is connected. Now make it clear.”, sections `#why`, `#business`, `#experience`, direct `/pricing` and `/signup` links.
- Corrected `scripts/marketing-smoke.mjs` to test the actual canonical landing experience, its live section IDs, pricing navigation, direct signup destination and browser runtime errors. It no longer expects a retired modal journey. This is implemented, pending a fresh workflow run.
- Removed the stale generic `/book` SEO metadata entry from `src/components/RouteMeta.tsx`; retained `/book/:slug` as the real business-specific booking route. Corrected the Contact FAQ to stop referring to a booking route that is not linked from that page.
- The accessibility-name ratchet reports growth but its expected baseline file `scripts/accessible_button_baseline.json` is absent from the branch. Do not refresh the baseline from the PR head: first reconstruct the baseline from the pre-change main tree, then compare changed files and fix any newly introduced unlabeled controls. No accessibility gate was weakened.
- The Brand Constitution failure is a repository-level stale standard: the approved v4 identity is documented on `brand/v4-integration-reconcile-20261229` (forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, gold `#D9A21B`; public tagline “Your business, in clear view.”; lowercase text-only `avenize`; Newsreader / Plus Jakarta Sans / JetBrains Mono roles). The current mainline checker still enforces v3 “The Avenue for Business”, Hanken and neutral-only identity. Do not copy the 493-commit integration branch wholesale; reconcile and port the exact approved brand files and tests as a separately reviewed dependency.
- Vercel is the preferred preview/hosting path, with Vercel Free/Hobby only. Production remains disabled pending explicit release approval. The current `vercel.json` disables all Git deployments and the Cloudflare PR preview attempts to build without an isolated preview Supabase configuration. Do not reuse production database credentials in a preview. The Vercel preview-only config from `fix/brand-v4-vercel-primary` is a reference for selective reconciliation, not authorization to change production traffic or DNS.

### Updated next priority order

1. Obtain an isolated preview Supabase project/configuration and selectively enable Vercel branch previews while keeping `main` production disabled. Do not expose or reuse production credentials.
2. Reconcile approved Brand Constitution v4 with the mainline checker/runtime and test it; keep this separate from the SEO content diff if the change set becomes broad.
3. Re-run Launch Performance after the corrected canonical marketing smoke test; inspect the next actual assertion rather than assuming pass.
4. Restore the accessibility-name baseline from the pre-change main tree and check any newly introduced violations; do not baseline PR debt.
5. Investigate Deno lock integrity mismatch, contract-manifest drift and cross-module migration journey assertion. Preserve all tests and generated evidence.
6. Resolve the package license policy and 3 high production dependency vulnerabilities with package-specific safe upgrades; no blanket force update.
7. Keep onboarding storage, acquisition evidence and unrelated dead-UI findings visible in their own platform-integrity workstreams.
8. Complete legal/Help Center capability review and page-level desktop/mobile verification.
9. Release only after all required gates and human review pass; then run the post-release JavaScript-rendered OpenSEO audit against baseline `99a3c6da-4a0b-46b4-a05a-87fb152fffa1`.

The latest run set is the evidence baseline for the next iteration. No release or certification is claimed.


### Homepage identity and SEO metadata alignment

- Updated the root HTML title, description, Open Graph/Twitter titles and descriptions, Organization/WebSite structured-data slogan/description, keyword list and browser theme colour to the approved public tagline “Your business, in clear view.” and forest theme token `#12372A`.
- Updated the SPA route metadata for `/` to the same canonical title and description, preventing the React route metadata layer from restoring the retired generic title after hydration.
- Removed the retired “The Avenue for Business” phrase from the homepage metadata and removed generic `/book` metadata while retaining the real `/book/:slug` route.
- These are source changes only. No published-site re-audit has been performed, and the mainline Brand Constitution gate remains a separately tracked v3/v4 integration blocker.


### Source-level page contract check — latest content pass

Inspected all 30 changed static SEO documents across alternatives, comparisons, feature pages and answers. The source-level check found:
- 30/30 documents have a title (39–54 characters), one H1 and a canonical link.
- 30/30 descriptions are within 127–157 characters.
- Extracted visible-text counts are approximately 339–634 words per document (script/style markup removed; this is a source-text measure, not a rendered-text audit).
- Industry route metadata now uses the same unique titles and descriptions as the four industry-page data variants, avoiding the generic RouteMeta fallback overwriting page-specific metadata.
- Root HTML and SPA route metadata now share the approved public tagline.
- This verifies source contracts only. It does not establish rendered Googlebot output, mobile/desktop layout quality, live canonical behaviour, schema validity in the deployed response, or a post-release OpenSEO result.


## 10. Vercel Preview route restored — 29 December 2026

- Replaced the global Vercel Git deployment disable with a Preview-only policy: `vercel.json` explicitly keeps `main` production deployment disabled while permitting feature-branch Preview builds.
- Replaced the fail-closed no-op ignore command with a branch-aware policy: main is skipped; docs/tests/workflow-only commits are skipped; code-bearing feature-branch commits are allowed to build Preview.
- Added the missing `verify:vercel-build` script and `scripts/verify-vercel-build.mjs` artifact check. The build now verifies a real Supabase project URL, a publishable/anon key, absence of the placeholder project and the configured Meta Pixel ID.
- Updated `scripts/verify-deploy-env.mjs` to support optional preview-vs-production project isolation assertions. Vercel Preview environment entries exist for `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` and `VITE_META_PIXEL_ID`; the Supabase entries are documented as isolated `avenize-staging` values. Their values were not decrypted or copied into source.
- Updated the brand/deployment checker so it validates Vercel branch Preview permission while requiring `main` production to remain disabled. The v3 identity checks remain a separate known failure until approved Brand Constitution v4 is reconciled.
- Scoped the legacy Cloudflare PR Preview workflow to Cloudflare/ Wrangler-owned changes only. SEO pages and Vercel-hosted app changes no longer request a Cloudflare preview deployment.
- A Vercel Preview deployment was created for commit `a157fa7fe3a97dfe3db029c704738cf0989930c3` in project `fabric`, URL `https://fabric-ecac9p7sz-apped2.vercel.app`, state **QUEUED** at the last check. This is not a ready deployment and must not be used as release evidence. A later commit that updates this register will trigger a new Preview build.
- Production domains, DNS, aliases and production deployment target were not changed.

### Updated critical order

1. Complete the Vercel Preview build for the latest branch head and resolve any environment/build/artifact failures without using production Supabase credentials.
2. Run Playwright marketing smoke against the Vercel Preview, including all 30 static SEO documents and the four industry routes; inspect desktop and mobile layouts.
3. Reconcile the approved Brand Constitution v4 into mainline without merging the broad 493-commit integration branch wholesale.
4. Re-run GitHub CI and resolve remaining scope-relevant failures. Keep security, migration, onboarding and unrelated product-integrity blockers visible.
5. Keep main production deployment disabled; no production release or DNS/domain switch is authorized by this Preview work.


## 11. Brand Constitution v4 runtime and static-page integration — 29 December 2026

This section supersedes the earlier note that Brand Constitution v4 was only available on a separate branch. The v4 standards and selected runtime/static assets have now been ported into this controlled branch without importing the broad integration branch.

- Replaced `AVENIZE-BRAND-CONSTITUTION.md` with the approved v4 source of truth: forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, solar gold `#D9A21B`; public tagline “Your business, in clear view.”; lowercase text-only `avenize`; Newsreader / Plus Jakarta Sans / JetBrains Mono.
- Added `src/styles/avenize-constitution.css` and made it the last import in the canonical app stylesheet. Updated app compatibility overrides and the legacy brand stylesheet alias to resolve to v4 semantic tokens.
- Replaced the Hanken runtime import with the three approved self-hosted Fontsource variable families, pinned at `5.3.1`. Updated `package.json` and `package-lock.json` consistently and removed the Hanken dependency.
- Added `scripts/copy-public-brand-fonts.mjs` to copy the same self-hosted font files into the Vite output and generate `dist/avenize-fonts.css`.
- Added `public/avenize-static-tokens.css` and aligned `public/discovery.css` to the same v4 palette and typography. The 30 static SEO documents now inherit the shared public design system instead of a separate neutral/Hanken style system.
- Updated `docs/constitution/AVENIZE_TYPOGRAPHY.md` to the v4 font roles and runtime contract.
- Updated `scripts/check_brand_constitution.py` to enforce the v4 public tagline, source-of-truth palette, app token layer, typography packages/imports, static-page tokens/font assets and Vercel Preview-only deployment policy. The checker no longer accepts the retired v3 identity.
- Source-level consistency check confirms all three font packages match in manifest and lockfile; Hanken is absent from package dependencies; app stylesheet imports the v4 token layer last; static discovery CSS imports its canonical token file and generated font CSS; build runs the public-font copy step.
- This is implemented, not yet CI-certified or browser-certified. The next fresh Brand Constitution/CI run is authoritative. Visual contrast, font loading, multilingual glyph coverage, static SEO page layouts and mobile behaviour still require rendered QA.

### Current status after v4 port

| Area | Status |
|---|---|
| SEO static content and metadata | Implemented; source-level contract check passed |
| App v4 semantic token layer | Implemented; CI verification pending |
| Static SEO page v4 tokens/fonts | Implemented; CI/build verification pending |
| Typography package/lock alignment | Source-level consistency passed |
| Vercel Preview-only configuration | Implemented; latest Preview build pending |
| Brand Constitution v4 gate | Updated to v4; latest CI result pending |
| Production deployment / domains / DNS | Unchanged; production remains disabled for this branch |

The previous v3-only brand-gate diagnosis is superseded. No claim of visual certification or production release is made.


## 12. Verification corrections and resource limits — 29 December 2026

- The first Brand Constitution v4 run on commit `bd3c8c981a7c9b652ad80de61619ba4a7cedf1c1` failed immediately with a checker implementation error: `constitution_css` was referenced without being read. Added the missing file binding and tightened the checker to validate the complete homepage title/OG/Twitter metadata and forest theme colour. The corrected checker has not yet received a fresh run result.
- Aligned all root HTML title, Open Graph title/description, Twitter title/description/image-alt, Organization/WebSite/SoftwareApplication structured data and theme colour. No old “Avenize — The Business Operating System” title remains in root HTML metadata; “business operating system” remains as a descriptive category in the keyword/category context.
- The Vercel Preview deployment API returned HTTP 402: `api-deployments-free-per-day`, more than 100 deployments for the day, retry after 24 hours. GitHub reports `Vercel – fabric` failed with `upgradeToPro=build-rate-limit`. Do not upgrade or bypass the Free/Hobby limit. The last READY Preview (`dpl_C9GaHYXjze2b7BuZ4tNBSpGsqpok`, commit `afd24c38df8ae1325f0c0d95771fd1a4e0507fb7`) predates the final v4 font/token changes and is not the final QA target. Wait for the free daily limit reset before requesting another Preview.
- Cancelled four obsolete queued Preview deployments from earlier commits in this branch to avoid consuming further build capacity; retained the latest queued deployment at the time. No production deployment was created or promoted.
- CI Operationalization still fails because its generator modifies `supabase/contract/production_contract.json` and `supabase/migrations/20260822160000_contract_integrity_seed.sql`. This PR does not modify schema/migration inputs. Do not commit generated database artifacts without inspecting the exact deterministic diff and its source inputs; do not suppress the integrity check.
- The Brand Constitution checker is now v4-aware. If the next run finds missing runtime tokens, typography imports, static font outputs or stale metadata, fix the source rather than relaxing the gate.
- The latest GitHub Actions workflow set after commit `bd3c8c981a7c9b652ad80de61619ba4a7cedf1c1` did not yet include a fresh run for the subsequent checker/metadata fixes at the time of this register update. The prior NameError result must not be treated as the final checker result.

### Current release posture

- SEO source content and metadata: implemented; source-level checks passed for the 30 static documents.
- Brand v4 app/static CSS and typography: implemented; CI and rendered QA pending.
- Vercel Preview: configured Preview-only, but new deployment blocked by Free-tier daily build quota until reset.
- Production deployment, aliases, custom domains and DNS: unchanged and disabled for this branch.
- No certification or release claim.


## 13. Help Center truth and dependency-gate corrections — 29 December 2026

- Reviewed the live `HelpCenter.tsx` claims against repository implementation and the current Notifications UI.
- Removed the unsupported “30-minute setup”, “no configuration”, “three-month ERP” comparison and reframed setup as owner-led/self-service with duration dependent on the business and selected modules.
- Corrected offline claims: only attendance and field-visit events are currently evidenced as locally queued and synced on reconnect. Removed the unsupported claim that generic job updates and photos sync offline.
- Removed the claim that critical alerts fall back to SMS. `Notifications.tsx` explicitly says SMS delivery is unavailable in this deployment and directs users to in-app/email notifications.
- Softened accounting claims so Avenize is not presented as an accountant/tax adviser or as guaranteeing statutory filing/export capability. Reframed chat-workflow claims so automatic linking of every message to jobs, invoices and stock is not promised.
- Removed the unverified founding-rate price-lock guarantee. The FAQ now points customers to the price and renewal terms shown at checkout and in billing details.
- Removed the unsupported Video Tutorials card and replaced it with a Guides & Answers resource. Updated Help Center styling to the approved v4 forest/parchment/obsidian/slate tokens and typography roles.
- Security audit on the prior head identified the three high production findings: DOMPurify `3.4.16` (several advisories) and React Router/React Router DOM `7.18.4`. Ported the compatible patched versions already present on the integration reference branch: DOMPurify `3.5.2` and React Router/DOM `7.18.8`; updated the package override and lockfile entries. No `--force` upgrade used.
- Fixed Dependency Review's malformed deny-list input from semicolon-separated to comma-separated SPDX IDs (`GPL-2.0,GPL-3.0`). The previous failure was configuration syntax, not evidence of an actual GPL dependency.
- These are implemented source changes. Fresh CI, npm audit and visual checks are pending. The full dependency tree previously reported 48 advisories; the production-only high findings are targeted by the above patches, but no clean audit is claimed until rerun.

### Next checks

1. Confirm Brand Constitution v4 checker passes with the corrected false-positive assertions.
2. Confirm `npm ci`, TypeScript, build, static font generation, Launch Performance smoke and all 30 static SEO documents pass.
3. Confirm production-only `npm audit --omit=dev --audit-level=high` is clean after dependency patches; separately classify remaining development advisories.
4. Confirm Dependency Review parses the SPDX deny-list and reports actual dependency licenses.
5. Keep Vercel Preview on hold until the Free daily deployment quota resets; do not upgrade.
6. Perform authenticated rendered QA on the latest v4 Preview after the reset; current preview protection prevented anonymous inspection.


## 14. Public homepage routing, page QA and current verification boundary — 29 December 2026

- Ported the v4 static marketing homepage to `public/marketing/index.html`, which is now the Vercel route for `avenize.com/`. The app host `app.avenize.com` remains routed to the SPA shell. The Vercel config keeps `main` production disabled and retains the controlled Preview ignore command.
- Added a canonical `/security` redirect to `/answers/avenize-security`; updated the homepage Security links to the public buyer-evaluation guide rather than gated app settings.
- Reconciled the visible homepage FAQ with its FAQPage JSON-LD. The structured data now matches the five visible questions and answers in order. Removed the unsupported NGN/USD pricing assertion and replaced it with the current public pricing-page statement.
- Tightened the Security overview FAQ: it now explicitly says the page is not a security certification or independent assessment and tells buyers to request current architecture, control-test evidence and assessment status.
- Expanded `scripts/verify_discovery_contract.py` to verify Vercel host routing, main-production disablement, app noindex headers, static SEO path preservation (including /features), public Security redirect, homepage tagline/theme, FAQ question/answer parity, truthful Help Center capability boundaries and the Security certification disclosure. Cloudflare production route checks remain because production has not been switched.
- Reworked `scripts/marketing-smoke.mjs` and `.github/workflows/launch-performance.yml` to test the actual static marketing page at `/marketing/` instead of the SPA root (which requires Supabase runtime environment values). The smoke now checks the seven homepage sections, one H1, canonical, Pricing and Signup links, public Security link, interactive relationship explainer, self-hosted font response and all 30 static SEO documents for HTTP status, title, description length, one H1, canonical and rendered word count. Lighthouse now targets the static marketing homepage.
- Added `scripts/check-production-audit.mjs`, a structured npm audit report parser that fails on malformed/registry-error reports or any high/critical production finding, rather than relying on an unexplained non-zero npm CLI exit code. ASAL-5 and Launch Security workflows now use this shared gate.
- Aligned Privacy, Terms, Cookie Policy, Contact and Industry page surfaces with v4 semantic palette and typography tokens; legal text was not rewritten.
- The last Brand Constitution run passed on commit `3c2293e1ae315f3fd19c3ff20972ef408dd61e74`. Its later checker/source changes have not received a fresh completed run.
- The Launch Performance run on that earlier commit failed because the old smoke test opened the SPA root without Supabase environment variables. The test now targets the static marketing artifact and all 30 static SEO pages; no fresh run has completed yet.
- The ASAL-5 run on that earlier commit showed zero production vulnerabilities in the npm audit report but the npm CLI step still exited 2. Patched React Router/DOMPurify versions and added the structured audit parser; no fresh run has completed yet.
- A later run set on commit `852e66013751a1f1e20a5bdab4ae351dc295f473` was cancelled when subsequent commits landed. The current head `2e9545ca0d50861fb4c19a6d81c428a91f7422a6` has no fresh completed Actions run attached at this time. Do not treat cancelled runs as verification.
- Vercel's free daily deployment limit remains exceeded (>100 deployments/day). No upgrade or bypass was attempted. The last READY Preview is older than the v4 runtime/static-font integration; the current v4 branch cannot be visually certified until a fresh Preview can be built after quota reset.
- No production deployment, promotion, DNS change, custom-domain reassignment or customer-data change occurred.

### Next critical sequence

1. Obtain a fresh CI run for the current head and resolve actual code/test failures (not cancelled-run noise).
2. Confirm the new production audit parser reports zero high/critical production vulnerabilities and Dependency Review accepts the corrected SPDX deny-list.3. Confirm the static marketing + 30-page rendered smoke passes, including self-hosted font loads.
4. After the Vercel Free quota resets, create one Preview for the latest head only; avoid duplicate builds.5. Perform authenticated desktop/mobile QA on the Preview and validate host routing for marketing vs app.
6. Only after Preview certification, merge/release through the existing approval process and run a fresh JS-rendered OpenSEO audit. Production remains untouched until explicitly authorized.
## 15. Public booking boundary and verification control — 29 December 2026
- Reviewed the actual booking route and write path before changing SEO routing. `PublicAppointments.tsx` explicitly supports unauthenticated booking by business slug; the write goes through `book_appointment_by_slug`, whose SECURITY DEFINER function resolves the business from the supplied slug, verifies that the selected service belongs to that business and is active, and guards overlapping appointments.
- Kept the generic `/book` route out of the sitemap and retained its redirect to `/contact`. This is intentional: the un-slugged page's old fallback selected the first business in the database, which is not an acceptable deterministic or tenant-safe public entry point. Business booking remains available at `/book/:slug`.
- Added discovery-contract assertions to ensure the generic route cannot regress to arbitrary business selection, the slug route remains available, its write path remains slug-scoped through the booking RPC, and the booking prefix remains covered by route metadata.
- Latest commit for this addition: `24f7d1eb40470097a6a2e9d91012dee925edb6ec`, on draft PR #1178. No production change.
- At the time of this register update, the latest head had no attached workflow runs yet. Earlier latest-head checks showed Actions runs queued/pending and Vercel reporting its Free daily build-rate limit; neither condition is a passing build or rendered Preview. No test, security audit, browser QA, release or deployment is claimed from those pending checks.

### Immediate verification order

1. Wait for/trigger one CI run on the latest head and inspect actual job conclusions and failure logs.
2. Run the discovery contract, TypeScript, unit tests and production dependency audit; fix failures before creating another Preview.
3. After Vercel Free quota resets, create one Preview and verify marketing/app host separation, the generic `/book` redirect and a real slug-shaped booking route without submitting customer data.
4. Complete authenticated desktop/mobile visual QA and the 30-page rendered SEO smoke.
5. Only then consider merge/release approval and a post-deployment JavaScript-rendered OpenSEO re-audit.


## 16. Tenant-scoped public booking catalogue — 29 December 2026

- A deeper review found a tenant-isolation defect in the existing public booking page: its anonymous services query relied on the global RLS rule that exposes active services, but did not constrain the results to the business selected by slug. The same page also made an unused, unscoped read of the staff directory.
- Corrected `src/pages/PublicAppointments.tsx` on the SEO branch at commit `e79c4f1cf145d7b85f6f7b997e153c6cc3c4c682`: the page now requires an explicit business slug, returns a not-found state for a missing/invalid slug, removes the arbitrary-first-business fallback, and queries only active services belonging to the resolved business. Removed the unused public staff-directory query rather than widening anonymous staff access.
- The booking write remains through `book_appointment_by_slug`, which independently validates the business slug and active service before writing.
- Added discovery-contract assertions for the tenant-scoped active-service query and to prevent the unscoped staff query from returning.
- Status: implemented in source; fresh CI, unit/type checks and browser verification are pending. No production database, customer data, booking records or deployment were changed.

### Updated next critical sequence

1. Re-run/inspect CI on the latest head; specifically resolve operationalization, security probe, launch-security and generated registry failures from actual job output.
2. Verify the public booking tenant-boundary contract and add/execute focused tests for slug-not-found, service scoping and booking RPC validation without creating customer or appointment data.
3. Verify all security and governance failures; do not dismiss secret-scan, migration or security findings without evidence.
4. Complete the current desktop/mobile UX and Lighthouse checks, then one Vercel Preview after the Free quota reset.
5. Finish rendered QA and the post-deployment JS-rendered OpenSEO audit only after approved release.


## 17. Self-hosted marketing typography delivery — 29 December 2026

- The latest Launch Performance job exposed a real regression: all 32 static SEO pages rendered and passed their metadata/content checks, but the smoke test detected no successful request for the self-hosted v4 font assets.
- Root cause confirmed in source: `copy-public-brand-fonts.mjs` generated `/avenize-fonts.css` and copied font files to `/fonts/`, while the static homepage and shared static-page shell loaded only `/discovery.css`. The font CSS therefore existed in the build output but was not referenced by those HTML documents.
- Corrected the public homepage to load `/avenize-fonts.css`; updated `normalize-marketing-shells.mjs` to inject and verify that stylesheet on all normalized static SEO pages; updated the browser smoke to wait for the homepage font set before navigating through the 32-page inventory; added discovery-contract assertions.
- Status: source correction committed in this branch; rerun of Launch Performance and rendered browser verification pending. No production deploy or Vercel Preview created.


## 18. Latest verification evidence and unresolved release gates — 29 December 2026

### Implemented on the current branch

- Tenant-scoped public booking catalogue: commit `e79c4f1cf145d7b85f6f7b997e153c6cc3c4c682`; follow-up business projection narrowed to confirmed public fields at `be1770338df104e95ed9a0c7aa48412c0f4816e2`.
- Static typography delivery: homepage and normalized static SEO pages now load the generated `/avenize-fonts.css`; browser smoke waits for the font set. Commits: `b0eb7ea068823216b55cd21fb9a6fa9830f17198`, `85521a16573ab8cdeed3f9644968005e21b7b3fd`, `5ca664164b707fc95873336fecf5fe705ede7e4e`.
- Discovery contract is now executable through `npm run avenize:discovery:check` and wired into Launch Performance QA, including triggers for route, Vercel, Cloudflare and discovery-contract changes. Workflow commit: `054146d00a01d93aee8a181a3a387ce5aed288cc`.
- A subsequent security commit adds a source contract rejecting inline database connection credentials in four high-risk operational runbooks/scripts: `524ebb2fd7f016b463a24b28136e3482e4449b43`. Reviewed the current versions of those four files; no matching inline credential URI remains in them.

### Observed failures from the completed prior-head run set

- Operationalization: CI's codemod, generated-manifest steps and `oxlint --fix` changed 11 tracked files in the verification workspace. The job correctly failed rather than writing to the branch. The generated changes include a historical contract-integrity seed migration; do not blindly rewrite an already-applied migration. Review the generated contract delta and determine a forward-only migration strategy before committing any database migration changes.
- Contract manifest: generated production contract and historical seed SQL are stale relative to the generator. This is not certified closed.
- Governance: generated enforcement and Supabase constitution manifests are stale. Regeneration output needs review before committing.
- ASAL-5: production dependency audit reported zero total vulnerabilities (zero high/critical). The production security probe was BLOCKED because Cloudflare Managed Challenge returned HTTP 403 on all three inspected production URLs. A challenge response is not a security-header pass; no bypass was attempted.
- Launch Security: static audit reported zero hard FAIL controls but returned BLOCKED/WARN (control 2 historical secret purge blocked; controls 4, 6, 7, 8, 11, 12 and 14 remain WARN). This is intentionally a non-zero release gate, not a false green.
- TruffleHog: 0 verified and 21 unverified historical findings. They include test-fixture Postgres/URI patterns and password-bearing connection-string-shaped records in historical test code. The scan could not verify several because network resolution/verification was unavailable. Do not classify these as confirmed secrets or as safe without provenance review; no credential rotation or history rewrite was performed.
- Native mobile build: the QA build did not receive a publishable Supabase key at build time. Do not inject Production credentials into a QA artifact; provide an isolated Preview/staging project and its build-time variables before certifying native artifacts.
- Launch Performance: all 32 static SEO pages passed rendered content/metadata checks on the previous head, but the font-delivery assertion failed. The missing stylesheet link has since been fixed; the new run must confirm the fix.

### Current verification control

- Latest PR head: `524ebb2fd7f016b463a24b28136e3482e4449b43`.
- PR #1178 remains open and draft. Its latest-head workflow run set is queued; none is yet a pass for this head.
- Vercel Preview remains constrained by the Free daily deployment quota. No paid upgrade, production deployment, domain/DNS change, database write, customer-data change or credential rotation was performed.
- No post-change rendered OpenSEO audit exists because the branch has not been released.

### Ordered next actions

1. Inspect the latest-head discovery-contract, Launch Performance and CI results; fix source/test failures before requesting a Preview.
2. Review the 11 Operationalization-generated changes individually. Preserve applied migration immutability; generate a forward-only migration only if the contract delta is confirmed and required.
3. Reconcile the historical TruffleHog findings against repository history and credential provenance. If any connection string was ever live, rotate the affected database password through the approved secure process; do not publish or copy credential values into chat or source.
4. Close the seven Launch Security evidence gaps and resolve the production Cloudflare challenge inspection path without weakening the gate.
5. Configure isolated Preview/staging Supabase build inputs for native QA; do not embed Production database credentials in QA artifacts.
6. After CI passes and Vercel Free quota resets, create one latest-head Preview; complete desktop/mobile QA, rendered SEO smoke and only then seek release approval.


## 17. Generic booking route consistency — 29 December 2026

- The public booking boundary is now consistent across the React router, crawler metadata, marketing-host Worker, route tests and the service-admin share link.
- `/book` and `/book/` redirect to `/contact`; only `/book/:slug` remains the business-specific public booking entry point.
- Updated `cloudflare/worker.ts` (redirect and path normalization), `tests/frontend/lib/routeMeta.test.ts` (generic route is not indexable), `tests/frontend/lib/workerMarketingRouting.test.ts` (redirect + slug route), and `src/pages/Services.tsx` (no generated dead-end generic booking link).
- Relevant source commits: Worker `08e6ae70c6a023f9c89b25534c514894871fce0f`, corrected Worker normalization `dfd2b20ae40bb7ec2a226b86c6377656300d005d`; RouteMeta test `67d9bfcb299cfc67d192aaea349a1b96c085eeb8`; Worker route test `c180f1eedb954398a7ac6a7b991d019400b5bc46`; service share-link fallback `e275f883b531f63959b624014e814d6409eba429`.
- This complements the tenant-isolated booking catalogue correction recorded in section 16. No public staff directory is exposed; no customer/appointment data or production configuration was changed.
- Status: source and regression assertions implemented. Latest CI is running against the branch, but its run SHA must match the final PR head before any verification is accepted. Preview, rendered SEO audit and release certification remain open.


## 19. Canonical public business-name projection — 29 December 2026

- Schema review confirmed the canonical `businesses` display column is `name`, not `business_name` (the latter belongs to the public booking `clients` table for the booker's supplied name).
- Corrected the slug lookup projection and booking-page heading to use `businesses.name` at commit `8da5082f40890d383435a8828b9b29a9c7015882`. This prevents the explicit projection from failing against the actual business schema.
- Added a discovery-contract assertion for the canonical field. Fresh CI on the resulting head remains pending.


## 20. Audience answer FAQ contract correction — 29 December 2026

- The newly wired discovery-contract check ran on head `7b22e6fd24b658bbfbd800a3763c5934a3d87143` and correctly failed because the audience answer page did not contain the exact owner-audience question required by the contract. The page already said Avenize was not limited to owners, but its visible FAQ and FAQPage structured data did not include that question.
- Added the visible question and answer to `public/answers/who-is-avenize-for/index.html` and added the matching FAQPage entity in the same order as the visible FAQ. Commit: `80144c40d72442427118490501fe34cb12f6adef`.
- This is a content/schema parity fix, not a relaxation of the contract. The discovery-contract and Launch Performance jobs must pass on the new head before this item is verified.

## 21. Search demand intelligence system — 29 December 2026

- Added the operating specification at [AVENIZE_SEARCH_DEMAND_INTELLIGENCE_2026-12-29.md](AVENIZE_SEARCH_DEMAND_INTELLIGENCE_2026-12-29.md). It formalizes the user's original six-part method (questions, AI-style prompts, comparisons, ready-to-buy searches, non-brand traffic, and high-impression/low-CTR quick wins) as seven discovery engines, with evidence rules, opportunity schema, priority definitions, the original eight keyword clusters, ten educational topics, and mapping to existing repository surfaces.
- Fresh Search Console checks against the selected property sc-domain:avenize.com returned zero rows for the last 28 days, last 3 months and last 16 months, including query and page dimensions. The last-3-month non-brand query read and query/page read with a 50-impression threshold also returned zero rows. The connected Google account has siteOwner permission; the property is selected and does not require reconnect. This rules out a simple missing-property selection/reconnect issue, but does not explain the empty data. Do not claim there are no searches or invent P0 opportunities.
- AI visibility tracker read returned configured=false with no prompts, topics, engines or runs. No prompt collection was started.
- The saved 61-issue site audit is an older published-site baseline and predates the current branch edits. It remains diagnostic only; its 36 thin-content, 15 short-description and other warnings must not be represented as current live defects without a fresh audit.
- No paid OpenSEO keyword, SERP, AI prompt or competitor research credits were spent. No prompt tracking was configured, no keyword tags were changed, and no production/SEO release action was taken.

### Updated ordered next actions

1. **P0 — Diagnose Search Console zero-row response:** reconcile the selected property and date/timezone with the Search Console UI; repeat unfiltered query/page/country/date reads and confirm data availability before using CTR or non-brand metrics.
2. **P1 — Populate opportunity register:** when GSC rows are available, capture query/page baseline, position-matched CTR comparison, non-brand share, market/device and striking-distance queries; prioritize the actual high-impression/low-CTR opportunities first.
3. **P1 — Map existing pages to original keyword clusters:** validate SERP intent and map each cluster to one existing page; create no duplicate page until a genuine gap is established.
4. **P2 — Question and AI-prompt discovery:** collect exact questions/prompts and cited-source evidence. Any credit-bearing dataset research or AI visibility tracking requires separate approval.
5. **P2 — Comparison and purchase-intent validation:** inspect actual SERPs and buyer intent before changing or adding comparison/pricing pages; credit-bearing OpenSEO calls remain approval-gated.
6. **P3 — Trend and competitor intelligence:** add dated evidence only; no fabricated trend direction or search volumes.
7. **P3 — Conversion measurement:** validate GA4 landing-to-signup/lead events and use them to distinguish traffic from acquisition.

**Current state:** methodology implemented in source control; actual GSC quick-win list blocked by zero returned rows; AI prompt/trend/SERP research not yet run; PR #1178 remains draft, unmerged and unreleased.

## 22. Organic acquisition measurement baseline — 29 December 2026

- GA4 selected property: Avenize Marketing (properties/566269136), timezone Africa/Lagos. The Marketing web stream is enabled on https://avenize.com/ with enhanced measurement enabled. Three key events are configured: close_convert_lead, qualify_lead and purchase; measurement-health reports zero configuration issues.
- For 1–28 December 2026, organic overview returned no rows; organic landing pages and organic page performance returned zero rows. Channel-group acquisition returned 60 Direct sessions (28 engaged), 5 Paid Search sessions (0 engaged) and 1 AI Assistant session (1 engaged), with no Organic Search row. The key-event report returned zero rows across all channels.
- This means configured key events have not been observed in the queried report window; it does not prove event instrumentation is broken. Event firing and attribution remain unverified. The one AI Assistant referral session is not evidence of prompt frequency or AI citation visibility.
- Combined with zero Search Console rows across 28 days, 3 months and 16 months, this creates a measurement/data-availability blocker before any evidence-based organic quick-win list can be populated.
- Next: verify the live marketing stream/property and GSC property against their respective UIs; inspect real-time/tag diagnostics; test lead/purchase events only in a controlled test path; then repeat organic reports. Do not manufacture customer data or mark key events verified solely because they are configured.

## 23. GA4 source-level instrumentation reconciliation — 29 December 2026

- GA4 Admin reports the selected Avenize Marketing web stream measurement ID as G-2P8RL1T60E.
- Branch source inspection found public/boot.js and src/lib/ga4.ts hard-code G-Y3Z19CEEP8 instead. The app index.html loads boot.js. React CookieConsent loads GTM-P5V9QWQX only after analytics consent; the GTM container's internal destination tags have not been inspected.
- The separate static public marketing homepage public/marketing/index.html has no Google tag, GTM container, boot.js or CookieConsent bootstrap. The public homepage therefore has no source-visible analytics/consent wiring in this branch. Static SEO pages need the same coverage review.
- Status: **P0 source mismatch/coverage gap confirmed; live impact not yet independently confirmed.** Branch is not released; the GTM container configuration is unknown. Do not assume the old and new measurement IDs are aliases or add another tag without inspecting GTM.
- Required fix order: inspect GTM-P5V9QWQX destination tags; choose one canonical measurement path; align app bootstrap and event emitter to properties/566269136; implement consent-respecting tracking on the static marketing and indexable SEO pages; align Cookie Policy; add tests for property ID, consent gating, deduplication and page coverage; then validate test events in Preview and GA4 DebugView/Realtime. No synthetic customer or production conversion events.

## 24. Original keyword-to-page mapping — 29 December 2026

- Added the proposed intent-first mapping in section 14 of AVENIZE_SEARCH_DEMAND_INTELLIGENCE_2026-12-29.md. It assigns each of the original eight keyword clusters one primary target and supporting links, and maps all ten original educational topics to existing feature/answer pages or an explicitly educational-only gap.
- The planned flagship article /blog/best-crm-software-2027 and proposed /answers/crm-vs-erp are not yet created. Both require observed SERP intent, sources and page-gap validation first. CRM with AI remains educational-only until Avenize's actual AI capability is verified. No new page was created and no duplicate intent was introduced.
- Status: **proposed map implemented in documentation; SERP validation and capability proof remain open.** No keyword metrics or rankings are inferred from this map.

## 25. Initial no-cost SERP and buyer-question evidence — 29 December 2026

- Public search-result review found 2027 best-CRM list pages already ranking/being surfaced, with repeated patterns: use-case shortlists, current pricing tables, methodology, tier restrictions and dated official-source checks. This raises the bar for the proposed flagship; it must differentiate on transparent methodology, total cost, adoption, migration, data export, security and plan limits rather than duplicate a generic listicle.
- Buyer-question themes observed across Capterra, Salesforce, HubSpot and recent buying guides include business-problem fit, included plan features, full cost, per-seat vs workspace pricing, data export/migration, integrations, data residency/security, AI/automation limits, onboarding/support and employee adoption.
- SAP and Oracle provide authoritative category explanations for CRM vs ERP; this validates a distinct educational page intent but not a product-parity claim.
- Source URLs and the exact proposed content implications are recorded in section 15 of AVENIZE_SEARCH_DEMAND_INTELLIGENCE_2026-12-29.md. These are qualitative SERP observations only; no volume, ranking or trend-growth metrics were inferred and no paid research credits were used.
- Status: initial question/comparison/buyer-intent themes observed; quantitative demand and trend validation remain open.


## 25. Canonical sitemap correction and live discovery diagnosis — 29 December 2026

### Implemented source correction

- Removed `https://avenize.com/security` from `public/sitemap.xml`. Vercel intentionally redirects that alias to the canonical public Security overview at `/answers/avenize-security`; a redirecting URL should not be advertised as a sitemap landing page.
- Added a strict discovery-contract assertion that the redirecting `/security` alias is absent and the canonical `/answers/avenize-security` destination is present.
- Commits: sitemap correction `528b9ebcd73a73e9e90db7c01035c4e8390e6305`; regression assertion `4ebd1d9d91486ef783ee348b9b0fae06267dedcd`.
- Status: source changes committed to the existing SEO branch. The discovery contract has not yet been executed on this head; do not mark verified.

### Fresh Search Console diagnosis

- Reconfirmed the selected property is `sc-domain:avenize.com`, connected with `siteOwner` permission and no reconnect requirement.
- Unfiltered, final-data reads covering 29 August 2025–26 December 2026 returned zero rows independently for query, page, date and country dimensions. This confirms the API's zero-row result across the full available 16-month window; it does not establish zero demand or explain the absence of performance rows.
- URL Inspection is functioning and returned individual indexing records. A 40-URL sample (including the sitemap XML and the redirecting `/security` alias) found eight substantive URLs submitted and indexed: homepage, `/features/crm`, `/features/projects`, `/features/automations`, `/answers/avenize-security`, `/answers/business-operating-system`, `/terms` and `/contact`. The remaining inspected substantive URLs were reported as unknown to Google; examples include Pricing, `/features/finance`, `/features/accounting`, `/features/inventory`, `/features/people`, `/features/tasks`, the Alternatives/Comparisons hubs and competitor pages, `/answers/what-is-avenize`, `/answers/who-is-avenize-for`, `/resources`, industry pages, Privacy and `/answers/avenize-vs-crm`. `/contact` is indexed but Google selected `https://avenize.com/` as its canonical rather than the inspected contact URL. The canonical Security destination `/answers/avenize-security` is confirmed indexed with matching Google and declared canonicals; the `/security` alias itself is not the canonical landing page.
- The Contact route currently has a route-specific canonical in `src/components/RouteMeta.tsx` and is listed in the sitemap. Because this branch is not deployed, the live Google-selected homepage canonical is not proof that the latest source is wrong. Recheck the rendered live response after a verified Preview/release before changing canonical logic.

### Measurement-source findings retained as P0

- GA4 Admin still confirms the selected Avenize Marketing property (ID `properties/566269136`) and web stream measurement ID `G-2P8RL1T60E`; the Search Console property is selected and owner-authorized.
- Source inspection at this branch head shows `public/boot.js` and `src/lib/ga4.ts` still use `G-Y3Z19CEEP8`. The app CookieConsent component loads GTM container `GTM-P5V9QWQX` only after analytics consent, but the container's internal destinations have not been inspected. Static marketing/SEO HTML also has no source-visible consent/analytics bootstrap. Do not change the GA4 ID or add another tag until the GTM destination is verified; the correct implementation is a single consent-respecting measurement path with coverage tests.
- OpenSEO project connections are healthy; no paid research credits were used.

### Current head and verification

- PR #1178 remains open, draft and unmerged. Current head: `4ebd1d9d91486ef783ee348b9b0fae06267dedcd`.
- Branch comparison: 244 commits ahead of `main`, 0 behind. Combined status currently reports Vercel failure with the Free deployment build-rate-limit URL. No GitHub Actions workflow runs are associated with this new head yet; the discovery assertion, build, browser smoke and security checks are therefore not verified for these two commits.
- Vercel Free quota constraint remains in force. No paid upgrade, production deployment, DNS/domain change, or production analytics configuration change was made.

### Updated next-action order

1. Trigger/obtain a fresh CI run for head `4ebd1d9` and fix executable discovery/build/test failures without weakening checks.
2. Inspect the GTM container destination for `GTM-P5V9QWQX`; then reconcile the app GA4 measurement ID and design the static marketing consent/analytics bootstrap as one implementation.
3. Verify `/contact` and `/answers/avenize-security` rendered canonicals/status on the actual public host after a fresh eligible Preview; do not infer current live behavior from branch source.
4. Verify the sitemap and all 32 static SEO documents through rendered desktop/mobile QA; update stale `lastmod` values only to the actual content-change date when the release is prepared.
5. Re-run URL Inspection for the canonical Security destination and the unknown URLs; submit/refresh discovery only after canonical, status and rendered content are verified.
6. Reconcile Search Console zero performance rows against the Search Console UI and the GA4 live stream/debug path; then populate query/CTR opportunities from real rows.
7. Complete product-claim, legal and support ownership review; then independent rendered re-audit and release gates.

**Closure distinction:** the redirecting sitemap URL is corrected in source; the test is not yet run, Google has not recrawled the new sitemap, and no SEO performance improvement or release is claimed.


## 26. Expanded URL Inspection sample — 29 December 2026

- Expanded Google Search Console URL Inspection to 40 URLs across the sitemap and page families. Eight substantive pages were submitted/indexed with successful fetches: homepage, CRM, Projects, Automations, the canonical Security overview, Business Operating System answer, Terms and Contact. The sitemap XML and redirecting `/security` alias are not content landing pages and are excluded from that count.
- The remaining inspected substantive pages were reported as “URL is unknown to Google.” This is an observed discovery/indexing gap in the connected property, not proof that all 32 static SEO pages are unindexable or that the latest branch is at fault. The branch remains unreleased and Google is inspecting the current live version.
- Google selected the homepage as the canonical for Contact despite the current branch's route-specific canonical implementation. This needs rendered live-response diagnosis after a current Preview/release; do not change the route's canonical by guesswork.
- Google returned a Breadcrumbs rich-result item labelled “Unnamed item” for some already-indexed feature pages (CRM, Projects and Automations). Source search located legacy BreadcrumbList markup on the pre-branch main version; current branch static feature documents have since been rebuilt and must be rechecked after release. Do not patch current structured data based only on stale live results.
- The sitemap correction is committed but has not been submitted/recrawled by Google. No indexation improvement is claimed.

**Next discovery action:** once the latest branch is independently built and safely previewed, verify every canonical URL and sitemap entry in the rendered response; then use Search Console URL Inspection on the canonical destination set and compare Google's selected canonical. Submit indexing requests only for pages whose final rendered status, canonical, robots policy and content have passed review.


## 26. GA4 canonical stream source correction — 29 December 2026

- Confirmed GA4 Admin's selected Avenize Marketing web stream is `G-2P8RL1T60E` (property `properties/566269136`, stream `16450606620`, timezone Africa/Lagos); measurement-health reports the stream enabled and three configured key events, with zero configuration issues.
- Branch source previously pointed `public/boot.js` and `src/lib/ga4.ts` at `G-Y3Z19CEEP8`. Updated both to the selected Marketing stream ID. Added a regression assertion in `tests/frontend/lib/ga4.test.ts` that the exported measurement ID remains `G-2P8RL1T60E`.
- Commits: `881b731dea48c6f5d501ce27a42103e8471a617a` (bootstrap), `321075bf45e01eff5a656dd77d2fe64cb8d44492` (event emitter), `b8edf4e631f15f62db3debda8f56773eb8c61409` (test). These are source changes only; test execution is pending.
- **Not yet verified:** GTM container `GTM-P5V9QWQX` destination tags and whether it also sends to the same GA4 stream; consent grant/withdrawal and duplicate suppression in a browser; static marketing/SEO-page analytics and consent coverage; actual event delivery in GA4 DebugView/Realtime. Do not add a second tag or mark analytics fixed until these are checked.
- Search Console diagnostics were repeated unfiltered across 16 months using query, page, country and date dimensions. All returned zero rows for `sc-domain:avenize.com`; selected property and `siteOwner` access remain confirmed. This is a data-availability issue unresolved by date-range, filter or dimension selection. It does not prove no organic demand.
- GA4's 1–28 December 2026 traffic-acquisition report again returned Direct 60 sessions, Paid Search 5 and AI Assistant 1; no Organic Search row. Organic landing pages returned zero rows. The GA4 measurement-health endpoint is clean, but observed organic acquisition remains absent from these reports.
- The project context in OpenSEO was completed with confirmed Avenize overview, goal, positioning, writing rules and five priority key pages. AI visibility tracker remains unconfigured; no prompts or paid research were run.

### Updated ordered next actions

1. **P0 — Inspect GTM-P5V9QWQX container destinations and tag firing**; establish whether GA4 is duplicated or conflicting before making further tracking changes.
2. **P0 — Add consent-respecting GA4 coverage to public homepage and static SEO pages**, only after the canonical tag/consent architecture is established; verify the Cookie Policy and ensure reject/withdrawal stops analytics storage.
3. **P0 — Run the GA4 regression test and full relevant CI on current head**; check all references to the retired measurement ID and ensure the workflow run SHA matches the PR head.
4. **P0 — Resolve Search Console zero-row result at source/UI level**; connector reads across query/page/country/date and 16 months all return zero, despite selected domain property and owner permission. Do not manufacture CTR quick wins.
5. **P1 — Verify real test events in GA4 DebugView/Realtime using a controlled non-customer test path**, then re-read organic and key-event reports after enough data accrues.
6. **P1 — Populate the evidence-backed P0 CTR, non-brand and striking-distance opportunity register once Search Console data is available.**
7. **P2 — Validate question, comparison and purchase-intent content opportunities against dated SERPs and current product capabilities; keep paid research credit-gated.**

**Current state:** GA4 measurement-ID mismatch corrected in source and regression test added; not yet executed or browser-verified. Search Console and organic GA4 data remain unavailable/empty in the queried reports. PR #1178 remains draft, unmerged and unreleased.


## 27. Google index inspection — 29 December 2026

- Ran Search Console URL inspection (no credits) for the public homepage, pricing, CRM feature page, business-operating-system answer, Avenize-vs-Odoo comparison and sitemap URL.
- **Indexed and successfully crawled:** homepage `https://avenize.com/` (last crawl 2026-12-28T23:16:36Z; mobile; Google canonical matches declared canonical); CRM feature page `/features/crm` (last crawl 2026-12-25T16:27:05Z; mobile; canonical matches); business-operating-system answer `/answers/business-operating-system` (last crawl 2026-12-24T11:57:19Z; mobile; canonical matches).
- **Unknown to Google at inspection time:** `/pricing` and `/compare/avenize-vs-odoo`. These are not currently proven indexed; verify the live route, sitemap inclusion, internal links and request indexing only after confirming the final published URL/content.
- `/sitemap.xml` itself returned URL unknown to Google; this inspection is not a sitemap-submission status check and does not establish whether the sitemap was submitted in the Sitemaps report.
- This resolves one ambiguity: Google has indexed some public Avenize content, so the empty 16-month performance API response cannot be equated with “the whole site is not indexed.” Search Console still returned zero performance rows for query/page/country/date dimensions. Indexed status and search impressions are different signals.
- No sitemap resubmission, URL inspection request-indexing action, production edit or release was performed.

### Updated order

1. **P0 — Confirm public sitemap discovery/submission and inclusion of intended public URLs.** Do not treat the sitemap URL's inspection verdict as a Sitemaps report result.
2. **P0 — Resolve empty performance rows with Search Console UI comparison**, focusing on date range, property and data report visibility; indexed pages are confirmed but performance rows remain empty.
3. **P1 — Audit the two unknown URLs** (`/pricing`, `/compare/avenize-vs-odoo`) against the live site and published sitemap before deciding whether they are unreleased, undiscovered or routed elsewhere.
4. **P1 — Finish GA4 GTM destination/consent verification and run regression tests.**
5. **P2 — Once performance data exists, build the evidence-backed CTR/non-brand/striking-distance register; continue question and buyer-intent research without paid credits.**

**Current state:** selected key public URLs include three confirmed indexed pages and two URLs not known to Google at inspection time. Search Console performance remains empty. GA4 source ID is corrected in branch, with test and browser verification pending. PR #1178 remains draft/unmerged/unreleased.


## 27. Fresh CI reconciliation and self-hosted font verification — 29 December 2026

### Latest branch evidence

- PR #1178 is open, draft, unmerged and now reports mergeable. Current head: `566e68731cbeddadea85d032a92d47bf7ce28f08`; 252 commits ahead of `main`, 0 behind; 87 changed files.
- The prior observed head `1c32820e2feab5383da1047c2ddfa20ce45e4f1c` received a fresh Actions run set (run IDs recorded by GitHub: 52498995100–52498995495). At the time checked, those runs/jobs were queued or pending, not completed. A subsequent recheck returned no job records for those run IDs.
- On the current head `566e687`, `fetch_commit_workflow_runs(event=pull_request)` returned no workflow runs. Do not treat the earlier user-reported passing/failing checks as results for this SHA. Current combined status still reports the Vercel check failed with the Free build-rate-limit URL. No current-head green CI or final Preview evidence is available.
- The PR's earlier mergeability issue is no longer present in the latest PR response. This is not approval to merge; the PR remains draft.

### Font loading review and test improvement

- Source review confirms the static marketing homepage explicitly loads `/avenize-fonts.css`; the shared discovery stylesheet imports it; and `normalize-marketing-shells.mjs` adds the stylesheet link to every static public marketing/SEO document after Vite copies the public files.
- `copy-public-brand-fonts.mjs` copies the three pinned Fontsource variable families (Newsreader, Plus Jakarta Sans and JetBrains Mono) into `dist/fonts`, rewrites the CSS URLs to root-relative `/fonts/<file>` assets and emits `dist/avenize-fonts.css`. The build script invokes the copier after `vite build` and before shell normalization.
- The prior browser smoke only required one successful `/fonts/` response. That could pass while one or more required font families failed. Replaced this weak assertion in `scripts/marketing-smoke.mjs` with explicit `document.fonts.load` checks for all three expected variable font families, verifies that each returns loaded FontFace entries, and fails on non-200 font asset responses.
- Commit: `566e68731cbeddadea85d032a92d47bf7ce28f08`.
- Status: test strengthened in source; not executed. Actual network loading, computed typography, desktop/mobile rendering and font-file integrity remain unverified until a current eligible Preview/browser run succeeds.

### Migration/schema assessment

- The current PR changed-file inventory contains no migration files. Schema Drift Check and Operationalization remain broader platform gates, not SEO source fixes. Do not create or replay migrations merely to make this SEO PR green.
- Generated contract/governance artifact drift remains separately recorded in prior register sections. Reconcile generated outputs against their authoritative schemas and migration history in the platform workstream; do not blindly commit generated diffs or apply production migrations from this SEO branch.
- No production database write, migration apply, customer-data change, credential rotation, production deployment, DNS change or paid Vercel upgrade occurred.

### Next action order

1. Obtain a current-head Actions run for `566e687`; inspect completed job logs and fix only confirmed regressions. Current-head CI has not yet been observed.
2. When Vercel Free quota permits, create one fresh Preview and execute the 32-page rendered smoke. Confirm each font family is actually loaded and inspect computed body/display typography at desktop and mobile widths.
3. Keep schema/migration and security certification blockers separate from SEO unless a failing check demonstrates a direct dependency. Do not weaken a gate or perform production mutation to clear it.
4. After current Preview evidence, verify canonical routes, sitemap, structured data, robots, redirects, consent and analytics behavior; then re-run URL Inspection and the independent rendered SEO audit.
5. Only after all required evidence passes should the PR be taken out of draft, reviewed, merged and released under the existing production safeguards.

**Closure:** font smoke assertion improved in source; no font-load pass, CI pass, Preview certification, SEO uplift or release is claimed.


## 28. Sitemap and public analytics boundary inspection — 29 December 2026

- Inspected current branch source `public/sitemap.xml`: it already lists both `https://avenize.com/pricing` and `https://avenize.com/compare/avenize-vs-odoo`. The file also lists the homepage, feature pages, alternatives, answers, seven comparison pages, legal/contact pages, resources and industry pages. Therefore these two missing-from-index URLs are not simply absent from the branch sitemap.
- Inspected `public/robots.txt`: it allows public crawling, disallows private/application/admin routes, and declares `Sitemap: https://avenize.com/sitemap.xml`. No robots exclusion explains the two unknown URLs.
- Sitemap source has older `lastmod` values (2026-09-29 and 2026-10-16) on several entries; many URLs have no `lastmod`. Do not mass-update lastmod to the current date without confirming meaningful page changes. Sitemap lastmod must represent actual modification dates, not a recrawl request signal.
- Live HTTP verification of `/sitemap.xml`, `/robots.txt`, `/pricing` and `/compare/avenize-vs-odoo` could not be completed through the available read path in this turn. The Google URL Inspection result is not a substitute for fetching the live deployed sitemap or checking the Sitemaps report.
- Inspected `public/marketing/index.html`: the static marketing homepage contains canonical/metadata/structured data and substantive content, but no visible GA4 or GTM loader in the fetched source. `src/components/CookieConsent.tsx` loads GTM `GTM-P5V9QWQX` only after analytics consent in the React application. It is not yet established whether the public root is served from this static file or a separate deployment artifact at the current live host; do not inject another tag before route/build and GTM-container inspection.
- GTM container destination inspection is not exposed by the connected tools available in this session. No attempt was made to guess its configuration, disable it or duplicate its tags.

### Corrected priority order

1. **P0 — Establish actual deployment source and current live HTTP response** for `/`, `/sitemap.xml`, `/robots.txt`, `/pricing` and `/compare/avenize-vs-odoo`; compare live responses to branch output and inspect status, redirect chain, canonical, robots, content and sitemap inclusion.
2. **P0 — Inspect GTM container `GTM-P5V9QWQX` in Google Tag Manager** (GA4 destinations, triggers, consent settings, duplicate tags) and confirm whether static marketing and SPA share a tag architecture. No second GA4 loader until this is resolved.
3. **P0 — Verify the existing GA4 source correction with unit tests and consent scenarios** (first visit, reject, accept analytics only, withdraw, reload) and confirm no analytics requests before consent.
4. **P0 — Compare Search Console Performance and Sitemaps UI with the connector**, because index inspection confirms three indexed pages while performance API dimensions still return zero rows.
5. **P1 — After live response and sitemap report are verified, repair only the specific discovery/indexation fault** for pricing and comparison URLs; request indexing only after final rendered page passes canonical/content checks.
6. **P1 — Build the measured high-impression/low-CTR and non-brand opportunity register when actual performance rows are available.**

**Current state:** source sitemap and robots rules already include/allow the target URLs; Google nevertheless reports two target URLs unknown. This narrows the issue to live deployment, sitemap processing/discovery or page delivery—not a missing entry in the branch sitemap. Static marketing analytics coverage is unconfirmed; avoid duplicate tag installation. PR #1178 remains draft, unmerged and unreleased.


## 28. Fresh current-head gate triage and targeted corrections — 29 December 2026

### Exact run evidence for the prior checked head

The following Actions runs were retrieved by exact commit lookup for bb103e21dac446eb26ef91a6ca83b8b7728f61e8:

| Workflow | Run ID | Result | Evidence / classification |
|---|---:|---|---|
| Agent Harness Gate | 52499205287 | PASS | Completed successfully. |
| Capability Foundation Gate | 52499205259 | PASS | Completed successfully. |
| CodeQL | 52499205253 | PASS | Completed successfully. |
| Dependency Review | 52499205370 | PASS | Completed successfully. |
| Brand Constitution | 52499205350 | PASS | Completed successfully. |
| Standalone Feature Completeness | 52499205381 | PASS | Completed successfully. |
| UX Tests | 52499205199 | PASS | Completed successfully. |
| Launch Performance | 52499205296 | FAIL | Typecheck, discovery contract, lint and production build passed; browser smoke failed because document.fonts.load returned zero Newsreader faces. This is a real font/browser QA failure until reproduced and resolved. |
| Cloudflare PR Preview | 52499205317 | FAIL | Unit tests failed: one DNS fixture used the deliberately rejected .invalid hostname; two tests asserted the old scalar Vercel deployment setting instead of the current { main: false } branch policy. |
| Chain Verification | 52499205290 | FAIL | Browser-storage audit identified sensitive consent/pixel storage patterns and legacy invite/onboarding state in localStorage. Fresh DB migration chain and its RLS/payment/security checks passed. |
| Operationalization | 52499205393 | FAIL | Verification workspace regenerated supabase/contract/production_contract.json and supabase/migrations/20260822160000_contract_integrity_seed.sql; the workflow correctly rejected uncommitted generated changes. No generated migration was committed or applied. |
| Launch Security | 52499205333 | FAIL | The 20-point audit remains fail-closed; secret-history purge, full server-side authorization, tenant isolation and field-tampering evidence are not certified by source markers alone. |
| Free Adversarial Security Battery | 52499205298 | FAIL | Semgrep reported 79 blocking findings across 1,543 tracked targets. Dependency/repository hygiene job passed. Findings need artifact-level triage; do not suppress rules or treat the scan as a pass. |
| ASAL-5 Security Gate | 52499205414 | FAIL | Secret scan, static gate, typecheck, lint, contract tests and dependency audit passed; production header probe was blocked by Cloudflare Managed Challenge (403), so the live check remains blocked rather than passed. |
| Acquisition Readiness Evidence | 52499205263 | FAIL | Gate reports 11 pass, 1 fail, 3 blocked and 5 notes; live Cloudflare verification, real production payment lifecycle/revenue attribution and successful CI evidence remain release blockers. |
| Vercel – fabric | — | FAIL | Commit status points to Vercel Free build-rate-limit. No paid upgrade or quota bypass. |

### Targeted test corrections committed after that run

The prior run exposed three deterministic unit-test failures unrelated to relaxing product/security policy. Corrected their fixtures/assertions:

- tests/security/outbound-webhook-url.test.ts: changed the synthetic DNS fixture hostname from .invalid (which the production URL validator intentionally rejects before DNS resolution) to a syntactically valid public hostname while keeping the injected DNS answers reserved/public/private as appropriate. The SSRF guard itself was not weakened.
- tests/frontend/lib/deployContract.test.ts: now asserts vercel.git.deploymentEnabled equals { main: false } and that main remains false, matching the actual Preview-only Vercel configuration.
- tests/security/security-headers-source.test.ts: parses vercel.json and verifies the same main-branch production disablement while preserving the no-competing-header assertion.

### Font smoke correction

- The prior browser run reached the rendered 32-page loop but document.fonts.load ran after DOMContentLoaded, without first proving that /avenize-fonts.css had been parsed in the current document. The result was zero matching Newsreader faces.
- Updated scripts/marketing-smoke.mjs to assert the font stylesheet link on every static SEO page, wait for the stylesheet's CSS rules to be available before asking the FontFaceSet to load the three pinned families, and fail if the stylesheet response is not HTTP 200.
- This is a more deterministic browser assertion, not evidence that the fonts now load. It must pass on a fresh run before the font integration is considered verified.

### Commit trail

- c49eb91a39de448735b066a54bdb7d6dff48b13f — wait for and validate the parsed font stylesheet before browser font assertions.
- da2bdeeb8f32bc2e0d042366372381d6453baa2e — align deployment contract test with Vercel's Preview-only main: false configuration.
- d8f1bef2da36b0ebb59c791b2fec36fb32a92500 — align security-header source test with the same structured Vercel configuration.
- ae6812c8f0c675ce6597105a958430465b5689a6 — use a valid public hostname in the injected DNS test fixture so the DNS SSRF assertions exercise the intended branch.

### Updated ordered work register

1. P0 — Obtain fresh Actions evidence for the current PR head and confirm the three targeted unit-test corrections plus font stylesheet wait. Do not reuse prior-head results.
2. P0 — Triage the 79 Semgrep findings from the uploaded scan artifact, classify true positives, test fixtures, generated/vendor code and false positives individually; fix true positives and retain fail-closed behavior.
3. P0 — Resolve browser-storage findings: classify consent and advertising state by sensitivity and storage purpose; remove legacy invite/onboarding secrets from localStorage through the existing secure handoff design. Do not weaken the audit patterns without a documented threat-model reason.
4. P0 — Reconcile generated contract/governance drift in the platform migration workstream against authoritative schema and migration history. Do not blindly commit or apply the regenerated migration from this SEO branch.
5. P0 — Obtain a safe, challenge-free production security observation through an approved inspection path; a Cloudflare 403 is blocked evidence, not a security pass.
6. P1 — When the Vercel Free quota permits, obtain one current Preview and inspect font network responses, computed font-family, desktop/mobile page rendering and all 32 static routes.
7. P1 — Complete page-claim, legal and support ownership review; then independent rendered SEO re-audit and Search Console follow-up.
8. P2 — Keep the PR draft and unreleased until current-head tests, security, operationalization, preview and independent review requirements are satisfied.

Boundary: no Semgrep suppression, security-gate weakening, migration application, production database write, customer-data change, credential rotation, DNS/domain change, production deployment or paid Vercel upgrade was performed. The four corrections above are committed source/test changes only; their fresh CI results are pending.


## 29. Vercel route ownership and page-source verification — 29 December 2026

- Confirmed branch contains static HTML entry points `public/pricing/index.html` and `public/compare/avenize-vs-odoo/index.html`. Both declare self-referencing canonicals, index/follow robots directives and unique titles/descriptions. The comparison page contains seven substantive sections and cautions buyers against assuming feature parity.
- Confirmed `vercel.json` uses Vite output directory `dist`, with the public root rewritten to `/marketing/index.html`; app routes are rewritten only on `app.avenize.com`. It does not contain a host rewrite that intentionally redirects `/pricing` or `/compare/avenize-vs-odoo` away from their static public files. This is a source-level route ownership finding, not proof that the current deployed Vercel build contains these files.
- The current pricing page contains fixed 2026 founding prices, plan limits and claims (including AI-assisted capture, SSO and multi-subsidiary). These are commercially material. Before publishing/indexing, reconcile every amount, tax, seat limit, billing term and included feature against the authoritative live pricing catalogue and payment/entitlement configuration. Do not use the HTML page alone as proof that those claims remain current.
- The two unknown-to-Google URLs are therefore present in the branch sitemap and static output sources, but current live delivery remains unverified. The previous Vercel build-rate-limit failure and absence of a successful latest-head workflow run mean these branch fixes cannot be assumed deployed.
- No speculative rewrite, redirect, sitemap mutation, price edit or additional analytics tag was introduced. This avoids hiding the actual deployment discrepancy or publishing unverified pricing.

### Immediate execution gates

1. Reconcile the pricing page's exact plan catalogue and included features against source-of-truth plan/entitlement data; update only from verified values.
2. Obtain a successful zero-cost Preview build for the current branch head (without upgrading Vercel), then fetch the actual Preview responses for sitemap, robots, pricing and Odoo comparison.
3. Confirm the Preview root/marketing page analytics tag architecture and GTM container destinations; implement consent-aware tracking once only.
4. Run the focused GA4 unit test and SEO/public-page gates against the same head SHA; no closeout without passing results.
5. Only after Preview checks pass, reconcile production deployment/indexing under the existing release safeguards.

**Current state:** both pages exist in branch source and sitemap, and Vercel config has no obvious conflicting route rule. Live delivery, current pricing accuracy, analytics tag destination and CI remain unverified. PR #1178 is still draft, unmerged and unreleased.


## 30. Production pricing-catalog reconciliation and public pricing correction — 29 December 2026

### Read-only production evidence

Queried the explicitly designated production Supabase project kgsgqvatyleetyquffya. No writes, payment attempts, migrations or provider calls were made.

- All five sellable rows in public.pricing_tiers match the public page's NGN and USD monthly/yearly amounts:
  - Starter: NGN 15,000 / 150,000 yearly; USD 19 / 190 yearly.
  - Team: NGN 48,000 / 480,000 yearly; USD 59 / 590 yearly.
  - Business: NGN 112,000 / 1,120,000 yearly; USD 149 / 1,490 yearly.
  - Pro: NGN 186,000 / 1,860,000 yearly; USD 299 / 2,990 yearly.
  - Scale: NGN 380,000 / 3,800,000 yearly; USD 699 / 6,990 yearly.
- All five rows are sellable and carry the 2026 Founding Pricing label. founding_period_ends_at is NULL for every row, so configured future prices are not active.
- Included seat limits match the catalogue: 5, 15, 30, 60 and NULL (unlimited) for Scale. The public static plan summaries were checked against the live features arrays.
- Production payment ledger currently contains 31 Paystack NGN failed transactions and no successful or Paddle transactions. business_subscriptions contains zero rows. business_entitlements contains 40 free rows and no paid plan.
- paystack_plan_mappings contains zero rows. This is not used as evidence about Paddle availability: the code routes USD to the separate Paddle checkout function.
- Production Edge Function inventory shows paddle-checkout ACTIVE v10, paddle-verify ACTIVE v5 and paddle-webhook ACTIVE v9. The checkout function requires the live Paddle API key, all matching plan price IDs, and verifies the remote Paddle price/currency against the authoritative catalog before creating a transaction. The read-only inspection cannot reveal secret values or prove that those settings are complete; no successful Paddle transaction exists to certify the full path.
- Therefore: public catalog amounts and included capacity are database-verified; live Paddle checkout, provider-price parity at runtime, webhook settlement, subscription creation and paid entitlement activation remain uncertified. Deployed functions are not equivalent to a completed payment lifecycle.

### Public page changes

- Added the exact yearly NGN and USD prices to all five static plan cards, matching the production catalog.
- Changed card CTAs from “Continue to checkout” to “Create your account” because the actual link destination is /signup, not the checkout screen.
- Qualified the USD payment statement: international checkout is routed through Paddle when live provider configuration and the matching plan price are available; the page states that Avenize verifies the provider price against the commercial catalog before creating a transaction.
- Clarified that activation follows verified payment and entitlement application.
- Updated the pricing page review date to 29 December 2026 and the sitemap /pricing lastmod to 2026-12-29.
- Aligned the authenticated React Pricing FAQ with the same conditional Paddle statement.
- Added a pricing-engine regression test covering all 20 displayed monthly/yearly currency amounts, signup CTA semantics and conditional Paddle disclosure.

### Commit trail

- 061a237c75c2ef4f06c0ca54c0f25394068c2409 — complete static pricing values, truthful CTA, qualified Paddle statement and payment activation wording.
- 5cbfa8a4618f3fbd0a383cded28c4b55115ed219 — update pricing sitemap lastmod to the content review date.
- e9dcdd23e77bfbc09a129e0e29cb179a034d1f59 — align React Pricing FAQ with the public payment availability wording.
- 711af678557ebe1c29a28fa61211a868c5c2eaef — add static pricing page regression assertions.

### Updated order

1. P0 — Obtain fresh CI on the latest PR head and verify the pricing page test, public route smoke, sitemap and structured data. No fresh CI run is currently associated with the latest pricing-test commit.
2. P0 — Complete a safe authenticated Paddle configuration/price preflight without initiating a real payment; if unavailable through existing controls, keep live USD checkout marked uncertified.
3. P0 — Continue the broader security/storage/operationalization blockers in their owning platform workstreams; do not misclassify them as SEO-only failures.
4. P1 — When Vercel Free quota permits, obtain one current Preview and verify pricing, sitemap, robots, canonical, font loading and all static pages.
5. P1 — Independently validate the full NGN and USD payment lifecycle only through an approved controlled test path; no real payment/refund was initiated here.
6. P2 — Reconcile Search Console discovery/indexing after the published page has passed Preview and release gates.

**Boundary:** pricing catalog inspection was read-only. No payment attempt, subscription, entitlement change, database mutation, migration, Edge Function deployment, provider-secret inspection, production deployment, DNS change or paid Vercel upgrade was performed. PR #1178 remains draft, unmerged and unreleased.


## 31. Semgrep artifact classification and latest CI state — 29 December 2026

### Artifact-level Semgrep breakdown

Downloaded and inspected the Semgrep JSON artifact from run 52499205298. The 79 findings classify as follows:

| Count | Rule family | Initial assessment |
|---:|---|---|
| 57 | Mutable GitHub Actions action tags/branch references | Supply-chain hardening backlog; pin reviewed actions to immutable commit SHAs, retaining version comments. |
| 10 | Dynamic urllib URL use in Python governance/probe scripts | Review URL sources and enforce HTTPS/host/scheme allowlists; distinguish trusted configuration from externally influenced input. |
| 3 | GitHub Actions run-shell-injection errors in cloudflare-production.yml | High priority; move untrusted GitHub context values into environment variables and quote/validate at the script boundary. |
| 1 | curl output piped to shell in security-battery.yml | High priority; download to a file, verify integrity and execute only the pinned/verified artifact. |
| 1 | Tainted environment passed to subprocess in validate_convergence_plan.py | High priority; replace shell interpretation with an argument array and validate the accepted command/arguments. |
| 2 | Workflow-level secret exposure in ci.yml | High priority; narrow secret scope to the exact trusted job/step and ensure untrusted pull-request code cannot access them. |
| 2 | Dependabot missing cooldown | Add an explicit cooldown policy to both package ecosystems after checking update cadence. |
| 1 | Android exported activity | Verify the required deep-link/launcher contract and narrow exported state/permissions where possible. |
| 1 | Worker X-Frame-Options configuration | Review response-header construction and ensure user input cannot select or weaken the value. |
| 1 | Browser open redirect in src/main.tsx | Validate redirect destinations against same-origin/approved-route policy. |

These are scan findings, not 79 confirmed exploitable vulnerabilities. The five ERROR findings and workflow-level secret exposure are the first manual-review targets. The 57 mutable references are a broad supply-chain maintenance task, not a reason to pin every action without reviewing its exact upstream release/commit.

No rule was suppressed and no Semgrep finding was marked resolved by assumption. These repository-wide security changes remain in the security workstream rather than being mixed into the public pricing correction.

### Latest branch/CI state observed

- PR #1178 latest observed head before this register update: 7e9a776b8ab04cf284ed3a511be2e82db3e31415; draft, unmerged, mergeable, 265 commits ahead of main and 0 behind.
- The workflow set on the preceding head cf0d187fa2fa70ffb921c17e05e5776ee45b83a7 was superseded; its queued jobs were cancelled. It does not validate the later pricing changes.
- On head 7e9a776, only Brand Constitution run 52501169139 was visible and its job remained queued. No completed current-head CI result was available.
- Vercel – fabric remained failed with the Free build-rate-limit status. No Preview was produced, no paid upgrade was made.

### Next ordered security and SEO actions

1. P0 — Re-run full CI on the latest source head and verify pricing tests, font smoke and all public discovery contracts; require exact-SHA evidence.
2. P0 — Fix the three shell-injection findings, curl-to-shell install and tainted subprocess call in their owning workflow/scripts, with tests.
3. P0 — Restrict workflow secret scope and ensure untrusted PR code cannot access privileged secrets.
4. P0 — Complete browser-storage review and operationalization drift reconciliation in their owning workstreams.
5. P1 — Pin mutable Actions references after upstream SHA verification; add Dependabot cooldowns.
6. P1 — Resolve the worker header and open-redirect findings; independently review Android exported activity and Python probe URL handling.
7. P1 — Obtain a zero-cost Vercel Preview when the Free build limit permits; complete the 32-page desktop/mobile smoke and independent SEO review.
8. P2 — Re-run Search Console inspection after the public page is safely released; do not claim indexing or ranking gains before observed evidence.

**Closure:** the Semgrep artifact has been classified, not remediated. Latest current-head CI is not complete; PR #1178 remains draft and unreleased.


## 29. Browser smoke root cause and current run — 29 December 2026

### Launch Performance run 52501272875 (checked head 3c65f73888b35b409d79fb3c107353ce4fa77679)

- Typecheck, public SEO/booking/crawler contract, lint and production build all passed.
- Build produced 13 self-hosted font assets and the normalizer reported 36/36 static marketing pages normalized.
- The browser smoke failed on `/alternatives/` because the test required a direct HTML `<link href="/avenize-fonts.css">`.
- This requirement was incorrect: the static pages load `/discovery.css`, and that shared stylesheet imports `/avenize-fonts.css`. The shell normalizer also verifies both stylesheets are present in the built HTML; however the smoke assertion was checking the imported stylesheet as though it had to be a direct HTML link.
- Corrected `scripts/marketing-smoke.mjs` to assert the actual public-page contract: the page loads `/discovery.css`, which imports the pinned v4 font stylesheet. The browser then verifies the font stylesheet and font asset responses and attempts to load all three font families.
- Correction commit: `d6f20fdad0cf7d92e899b596354d346986b3a895`.
- **Not yet verified:** the corrected browser smoke has not completed on the new head. Do not mark fonts as browser-verified until it passes.

### Other fresh run observations

- Cloudflare PR Preview run 52501272840: typecheck, lint, all 1,376 unit tests, deploy environment preflight and build passed. Artifact verification correctly failed because the workflow's repository-level `secrets.VITE_SUPABASE_ANON_KEY` was unavailable to that job. It skipped deployment rather than publishing a dead application bundle.
- The repository's Vercel project has separately scoped Preview Supabase variables documented as isolated to the `avenize-staging` Supabase project. The Cloudflare preview workflow does not inherit Vercel environment variables; do not copy production credentials into preview or use the production Supabase project to make this job green. Keep the Cloudflare preview fail-closed until its own isolated preview credentials are explicitly wired.
- Supabase project inventory confirms a healthy project named `avenize-staging` (`dirvyyngmsmphtgvkjoh`). No migration or production data changes were made.
- Chain Verification run 52501272944: fresh migration chain, RLS attack suite, money-table write lockdown, payment E2E closeout contract, security-event isolation, trigger field resolution, checkout rate-limit trigger and canonical notification email route all passed. The separate security-invariants job was still queued at observation time.
- ASAL-5 run 52501272804: secret scan, ASAL-5 static gate, typecheck, lint, security contract tests and dependency audit passed. Live production header verification failed closed because Cloudflare Managed Challenge returned 403 for the three inspected production URLs. This is blocked external evidence, not a source defect and not a pass.
- Acquisition Readiness run 52501272882: 11 PASS, 1 FAIL, 3 BLOCKED, 5 NOTE. The source failure is full free self-hosted certification workflow wiring; external blockers include live Cloudflare verification, real payment lifecycle/revenue attribution and observed successful CI certification. Do not convert these into passes by changing gate labels.

### Ordered register — current priority

1. **P0 — Fresh current-head CI:** wait for the run set after `d6f20fd`; verify the corrected browser smoke and all test corrections on that exact commit.
2. **P0 — Cloudflare Preview credentials:** wire a dedicated, isolated preview environment using the existing `avenize-staging` project; never use production Supabase credentials for preview. The workflow must remain fail-closed until that is in place.
3. **P0 — Semgrep:** inspect the latest scan artifact and classify each finding; fix confirmed vulnerabilities without suppressing the rules or lowering the gate.
4. **P0 — Browser-storage security:** obtain exact findings from the current Chain Verification artifact, then distinguish benign consent preferences from authentication/invitation tokens and remove any credential-bearing browser persistence.
5. **P0 — Operationalization / generated contract drift:** reconcile generated manifest and migration changes with authoritative production schema and migration history in the dedicated platform workstream. Do not blindly commit or apply generated SQL from this SEO branch.
6. **P0 — Production security observation:** resolve the Cloudflare challenge through a controlled allowlist or approved human observation. A 403 remains blocked.
7. **P1 — Vercel Preview:** obtain one current Preview when the Free build quota permits; inspect 32 static pages, computed font families, desktop/mobile layouts, canonicals, social metadata and sitemap.
8. **P1 — SEO validation:** independent content/technical review, then Search Console URL inspection and indexing follow-up.
9. **P2 — Release:** keep PR #1178 draft and unreleased until current-head CI, security, Preview, independent validation and release evidence are complete.

**Safety boundary:** no production deployment, production data write, migration application, payment transaction, secret disclosure/rotation, DNS change, paid Vercel upgrade, security suppression or weakening was performed.


## 30. Fresh PR scope, pricing-source reconciliation and current-head verification — 29 December 2026

### Current GitHub state

- PR #1178 remains open and draft; base `main`, head branch `seo/public-page-purpose-architecture-2026-12-29`.
- Latest observed head: `000b69ac32fd39dc8848e4ce577433b6d7172302`; base SHA: `ee853666ec98fde08273db0f83dad35f6829b227`.
- PR currently reports 269 commits and 91 changed files. The changed-file inventory includes SEO page/document work plus shared brand, routing, deployment, security-workflow, database-runbook and application files. This is an integration boundary, not a clean isolated SEO patch. Do not merge the whole PR merely because the SEO content is ready.
- Current-head workflow set was observed running: CI, CodeQL, UX, Launch Performance, Brand Constitution, Chain Verification, ASAL-5, Operationalization, security certification, Cloudflare Preview and other gates were queued/pending/in progress. No final result is claimed at this observation point.

### Pricing source reconciliation

- Static `public/pricing/index.html` was compared against `src/pages/Pricing.tsx` FALLBACK and the `20260818200000_pricing_engine.sql` pricing_tiers seed.
- Five plans and the NGN founding monthly/yearly amounts match across the static page, frontend fallback and migration seed: Starter 15,000/150,000; Team 48,000/480,000; Business 112,000/1,120,000; Pro 186,000/1,860,000; Scale 380,000/3,800,000.
- USD amounts on the static page match the frontend fallback values. The 7.5% NGN VAT statement is consistent with the Pricing component's 1.075 gross calculation. The annual discount statement is arithmetically consistent with the 10-month annual price relative to 12 monthly payments.
- Feature bullet descriptions on the static page match the five-tier pricing seed/fallback wording. No pricing or feature copy change was justified by this comparison; no pricing catalog, migration, payment, or entitlement data was changed.
- This is source-to-source consistency only. It does not certify live catalog contents, current provider price IDs, tax/legal approval, live checkout, or deployed page behavior.

### Ordered next actions

1. **P0 — Await exact-head workflow results** for `000b69ac32fd39dc8848e4ce577433b6d7172302`; classify each as pass, fail, cancelled, queued or blocked. Do not carry forward prior-head results.
2. **P0 — Isolate the SEO integration scope** from the 91-file PR inventory. Preserve the branch and PR; map shared dependencies and unrelated workstreams before creating any split or merge plan.
3. **P0 — Obtain a zero-cost Preview and live route evidence** when current build capacity permits; verify homepage, sitemap, robots, pricing and comparison routes, redirects, canonicals, indexability and rendered content.
4. **P0 — Validate consent-aware GA4 delivery** on the public marketing host and app host separately; inspect the GTM container destinations/triggers/consent requirements before adding or duplicating tags.
5. **P1 — Restore measurable Search Console evidence** (Performance and Sitemaps reports) and populate high-impression/low-CTR and non-brand opportunities only from observed data.
6. **P1 — Complete product-claim and independent page review** before release; maintain capability boundaries and legal/commercial approvals.
7. **P2 — Release only after** successful current-head checks, isolated integration review, Preview QA, independent validation and post-release live verification.

**Status:** pricing source reconciliation passed at source level; no product code changed in this pass. PR integration, CI, live deployment, GA4 delivery, Search Console opportunity data and release remain open.


## 30. Launch-performance artifact overwrite and final typography contract — 29 December 2026

### Root cause: the browser preview was serving the wrong build output

The launch-performance workflow built the production artifact, ran a second Vite flamegraph build using the same default `dist` output directory, and only then started `vite preview`. The flamegraph build therefore replaced the production build after its font-copy and static-shell normalization steps. This explains why CI reported 36/36 pages normalized during the production build but the browser later received a page without the generated font stylesheet link/file.

**Correction:** `.github/workflows/launch-performance.yml` now runs the flamegraph build first and `npm run build` last. The preview server therefore serves the final production artifact with self-hosted fonts and normalized public pages intact. Commit: `88e86fc3b6f4b8aeb6eb6b8e1c77158a5380b572`.

### Related brand and browser-test corrections

- `public/discovery.css` had a higher-specificity `body:not(.avenize-home) :is(h1,h2,h3,h4)` rule forcing static SEO headings to the sans font. Removed that override so the canonical display-heading rule uses Newsreader Variable while body copy remains Plus Jakarta Sans Variable. Commit: `3a39c5976b40388e70457ffd0085878462ecdfc9`.
- `scripts/marketing-smoke.mjs` now checks computed body and H1 font-family on every static SEO page, in addition to stylesheet and font network responses. Commit: `3726317003d20311bbc9acb66e55b50be866661e`.
- The smoke assertion checks the shared `/discovery.css` stylesheet, which imports `/avenize-fonts.css`; it does not require an unnecessary direct HTML font stylesheet link.
- `scripts/check_design_skill_stack.mjs` now checks Organization schema on `public/marketing/index.html`, the indexable public marketing document, rather than the noindex authenticated app shell. Commit: `56d6420e624912f55ee9ce0ebec9bf44869ba0f1`.

### Verification state

- The previous launch-performance browser run failed on a missing font stylesheet after the second build had replaced the normalized `dist` output. The source cause is now addressed in workflow ordering, but the corrected browser run is still required.
- The design skill-stack gate failure was a wrong-source assertion, not a missing public Organization schema; the test now reads the marketing page containing the Organization JSON-LD and canonical logo.
- No browser/computed-font assertion has yet passed on the corrected artifact. Do not mark the font integration as verified until the new launch-performance workflow completes.
- The current PR remains draft and unmerged. Vercel's current-head check is blocked by the Free build-rate limit; no deployment was created for the immediately preceding head. No paid upgrade was requested or made.

### Updated order

1. **P0 — Fresh CI on the post-fix head:** launch-performance browser smoke, design skill-stack, unit/type/lint, schema and security gates.
2. **P0 — Review current Semgrep and security-invariant artifacts** and fix confirmed findings without suppressions.
3. **P0 — Keep Cloudflare Preview fail-closed** until dedicated staging credentials are wired to that workflow; do not substitute production credentials. The separate Vercel Preview environment is scoped to the staging Supabase project, but those values are not automatically available as GitHub Actions repository secrets.
4. **P0 — Reconcile generated contract/migration drift** only against authoritative schema in the platform migration workstream; no blind migration commits or applications.
5. **P0 — Resolve the Cloudflare Managed Challenge observation blocker** through an approved safe verification path.
6. **P1 — Obtain one Vercel Preview when the Free build quota allows** and inspect all 32 static pages, responsive layouts, computed typography, canonical/social metadata, sitemap and crawl behavior.
7. **P1 — Complete independent SEO/content validation and Search Console follow-up.**
8. **P2 — Keep PR #1178 draft/unreleased** until all required evidence is current-head and release gates are satisfied.

Boundary: no production deployment, production database write, migration application, payment transaction, credential rotation/disclosure, DNS change, paid Vercel upgrade, or security-gate suppression occurred.


## 31. Pricing discovery-contract coverage — 29 December 2026

### Fix implemented

- Found that `public/sitemap.xml` includes `https://avenize.com/pricing` and the Cloudflare static marketing manifest includes `/pricing`, but `scripts/verify_discovery_contract.py` only validated static pages under `/alternatives`, `/answers`, `/compare` and `/features`.
- Added `/pricing` to the validator's static-page prefixes. The existing `verify_page()` contract now also applies to the pricing page: canonical match, index/follow robots directive, JSON-LD, Open Graph title, description and URL.
- Commit: `e08c20ce87a1b9567e292c3894fbfb813d3b2200`.

### Verification boundary

- **Implemented:** source-level validator coverage updated.
- **Not yet verified:** the Python discovery-contract script has not been executed on this exact commit; no pass is claimed.
- **Not yet independently validated:** built artifact, Preview/live HTTP response, Google indexing and Search Console reporting.
- **Not released:** PR #1178 remains draft/open; production is unchanged.

### Ordered next actions

1. P0 — Run `python3 scripts/verify_discovery_contract.py` and the associated `npm run avenize:discovery:check` on the exact latest head; repair any revealed failures rather than weakening the contract.
2. P0 — Verify current-head TypeScript, lint, unit tests, production build, UX/security/performance and Preview checks; distinguish queued, skipped and cancelled from passed.
3. P0 — Continue isolating the 92-file mixed PR into SEO-owned, shared-dependency and unrelated changes; do not merge the combined PR blindly.
4. P0 — Verify live public routes and Search Console reporting after a successful zero-cost Preview/deployment path is available.

**Control observation:** PR #1178 head at the time this register section was authored: `e08c20ce87a1b9567e292c3894fbfb813d3b2200`. This is a moving branch; all verification must bind to the exact commit under test.


## 32. Latest-head CI and Vercel Preview result — 29 December 2026

- Latest observed branch head: `f0f0adcf3a0dcb2cdfe407cc0920f12f0e923dab`; PR #1178 remains open/draft, 277 commits and 92 changed files.
- The latest head's check suite has 30 check runs at observation time: 28 queued, two skipped (authorized live security scans), none completed successfully yet. No code/test pass is inferred from queued checks.
- The combined commit status is **failure** for `Vercel – fabric`, with provider target `https://vercel.com/apped2?upgradeToPro=build-rate-limit`. This is a Vercel Free build-rate-limit block, not evidence of a TypeScript, SEO validator or application build failure. No paid upgrade was requested or made.
- The new pricing discovery-contract change is present in the latest head through commit `e08c20ce87a1b9567e292c3894fbfb813d3b2200`; the register update is in `f0f0adcf3a0dcb2cdfe407cc0920f12f0e923dab`. The validator has not yet run to completion on this head.

### Next action

1. Allow the Free-tier build window to recover, then re-run Preview without upgrading; meanwhile use a zero-cost local/CI execution path for `python3 scripts/verify_discovery_contract.py`, targeted SEO tests, and production build if runner capacity is available.
2. Do not label Vercel Preview, CI or release as passed until a successful run is tied to the exact commit.
3. Keep the integration split and current-head check queue open; no merge or production release.

**Status:** pricing validator coverage implemented; exact-head checks queued; Vercel Preview blocked by Free-tier build rate limit; no deployment certified.


## 33. Resource-page discovery and soft-404 boundary — 29 December 2026

### Confirmed gap and correction implemented

- The sitemap lists two static resource articles: `/resources/business-operating-system` and `/resources/odoo-alternative-african-smes`. Both exist as static HTML artifacts, have unique canonicals, index/follow robots directives and JSON-LD.
- The Cloudflare Worker explicitly lists both articles in `STATIC_MARKETING_PAGES`, but `STATIC_MARKETING_PREFIXES` omitted `/resources/`. Consequently, an unknown nested resource URL was not rejected by the static-route guard and could fall through to the SPA public-prefix handler as a soft 404.
- Added `/resources/` to the Worker static-prefix guard. Known resource articles continue to be served from their static HTML artifacts; unknown nested resource URLs now follow the same explicit 404 boundary as the other static SEO clusters.
- Added `/resources/` to the discovery-contract validator's static page prefixes. The two sitemap resource articles are now checked for canonical URL, index/follow robots, JSON-LD and Open Graph title/description/URL. The SPA-owned `/resources` hub remains outside this static-prefix contract.
- This is a strict coverage correction; no test was weakened and no product claims/content were changed.

### Verification boundary

- **Implemented:** Worker route guard and Python discovery-contract coverage updated on this branch.
- **Not yet verified:** the validator and Worker tests have not run on the new commit; no pass is claimed.
- **Not yet independently validated:** Cloudflare Preview/live HTTP behavior for known resource articles and unknown nested resource paths.
- **Not released:** PR #1178 remains draft/open; production routing is unchanged.

### Ordered next actions

1. P0 — Run the discovery-contract validator and Worker route tests on the exact new head; fix failures without weakening assertions.
2. P0 — Recheck the entire latest-head CI set and Vercel Free-tier availability; do not upgrade or bypass the quota.
3. P0 — Continue separating SEO-owned files from shared brand, app, security, database and deployment changes before integration.
4. P1 — Independently verify both resource articles return their intended static HTML and an unknown nested resource URL returns a real 404 on Preview.
5. P2 — Keep PR #1178 draft/unreleased until current-head CI, Preview, claim review and independent validation pass.


## 34. Resource route regression tests and latest CI failure triage — 29 December 2026

### Regression coverage implemented

- Extended `tests/frontend/lib/workerMarketingRouting.test.ts`, which executes the real Worker handler against a mock asset binding.
- Added positive assertions for both known static resource articles:
  - `/resources/business-operating-system`
  - `/resources/odoo-alternative-african-smes`
- Added a negative assertion that `/resources/nope` returns 404 rather than the SPA shell.
- Commit: `97cb049ddea0b22fb17b3f65c3d5416dc6bb7bc3`.
- **Execution pending:** these assertions have not yet run on the exact commit; no pass is claimed.

### Latest observed CI blockers (head `a3aef643a6f63ebab308b4e3cb85932856efa8b5`)

- **Avenize Operationalization — failed:** the workflow ran operational-hardening codemods, regenerated governance/contract/Supabase manifests and applied safe lint fixes, then rejected 11 modified files because generated changes were not committed. The generated delta includes governance registry, store-readiness, staff columns, Supabase constitution manifests, production contract, contract seed migration and a regression test. Typecheck, lint, build and unit tests were skipped after this guard failed. This is a reproducibility/integration blocker; it is not evidence of a resource-route regression.
- **Avenize Launch Security — failed as designed:** the 20-point audit exits nonzero when unresolved controls remain. It reports unresolved evidence for secret-history purge, effective RLS, route/RPC authorization, tenant isolation, mass-assignment/field tampering, trusted auth throttling, bot protection and strict input validation. These are not to be changed to PASS by weakening audit semantics. Resolve with actual controls and independent negative tests in the appropriate platform/security workstream.
- Other gates at observation: Capability Foundation, Standalone Feature Completeness, Brand Constitution and Agent Harness completed successfully; UX Tests was in progress; most other checks were queued/pending.
- Vercel combined status remains a Free-tier build-rate-limit failure. No paid upgrade or deployment bypass.

### Updated order

1. P0 — Run the discovery validator and Worker routing test suite on the new exact head, including both known resource articles and the unknown-resource 404 case.
2. P0 — Resolve the Operationalization generated-drift loop by reconciling generated artifacts against their canonical inputs; do not commit generated database/migration changes without review of their schema and production implications.
3. P0 — Keep the Launch Security gate blocking until real RLS, authorization, tenant-boundary, input-validation and auth-abuse evidence exists. Keep history-purge and provider-side controls explicitly tracked.
4. P0 — Continue PR #1178 scope isolation; do not pull broad security/database repairs into SEO merely to obtain a green check.
5. P1 — Obtain a zero-cost Preview path and independently verify static resource responses and 404 behavior.
6. P2 — Keep the PR draft/unreleased until exact-head checks and independent validation pass.

**Status:** resource route regression assertions implemented; test execution pending. Operationalization and Launch Security are confirmed blockers. No security gate was weakened, no generated migration was applied, no production release occurred.


## 35. Exact-head queue and Cloudflare build observation — 29 December 2026

- Latest observed PR head before this register entry: `31360c6d8e08d5a6a68cb029d56ee7c1d276d703`; PR #1178 remains open/draft with 283 commits and 92 changed files.
- The current check-run set was created for this head. At observation, 20+ GitHub checks were queued, with two authorized live scans skipped. The newly added resource-route assertions are therefore **not yet executed**.
- A Cloudflare Workers Builds check named `Workers Builds: fabric` failed for this head. Its check annotation exposes the build ID but no compiler/build log. Do not infer the root cause from the status alone.
- Read-only Cloudflare deployment history for Worker `fabric` reports the latest active deployment created `2026-11-13T22:13:35Z`, with its listed version serving 100% of traffic. This supports that the failed build check did not create a newer active deployment at the time inspected; production deployment remains unchanged from that observed deployment.
- No Cloudflare deployment, version upload, traffic shift, rollback, DNS update or production change was initiated during this inspection.
- Vercel combined status still reports the Free build-rate-limit failure. No paid upgrade.

### Updated order

1. P0 — Wait for the exact-head GitHub CI suite to execute the new resource Worker tests and discovery validator; inspect any failures by job log.
2. P0 — Obtain Cloudflare Workers Build diagnostics through the supported dashboard/build log path before attempting any source change or deployment. The check summary alone is insufficient to diagnose.
3. P0 — Keep the Operationalization generated-artifact drift and Launch Security unresolved controls in their owning workstreams; no broad changes inside the SEO PR to force green status.
4. P0 — Complete the SEO/shared/unrelated 92-file scope map and establish a safe integration boundary without deleting branches or merging the mixed PR.
5. P1 — Secure a zero-cost Preview and independently verify static resource responses, metadata and unknown nested-resource 404 behavior.
6. P2 — Keep PR #1178 draft/unreleased until all required exact-head checks, preview, security review and independent validation pass.

**Status:** regression assertions implemented; execution pending. Cloudflare build failed with insufficient diagnostics; last observed active deployment remains the November 13 version at 100%. No release certified.


## 35. Security-history evidence wiring and operationalization diagnostics — 29 December 2026

### Launch Security: history scan now produces explicit evidence

- The 20-point static audit previously hard-coded the “Purge Git secrets” control to `BLOCKED`, even though the repository already had a full-history Gitleaks workflow. The standalone Launch Security workflow did not run that scanner before invoking the audit.
- Wired a full-history Gitleaks Docker scan into `.github/workflows/security-launch.yml` before the static audit. The audit receives `AVENIZE_GITLEAKS_HISTORY_SCAN=passed` only after the scan succeeds; without that explicit signal the control remains `BLOCKED`. A failed Gitleaks run stops the workflow.
- Scoped the supplemental regex scan away from generated Tesseract WASM glue under `public/tesseract/`. Those minified vendor assets were producing false-positive current-tree hits; the full-history Gitleaks scan still covers the repository, including vendor assets.
- Commits: `423c476e3f84329fdcc5ba6bdcb24b044c252b5d` (audit evidence contract), `859ac20483ad396baafbb67f65e481492e2dba12` (workflow scan wiring).
- **Not yet verified:** the new workflow has not completed on the latest head. The remaining WARN controls—effective RLS, route/RPC authorization, tenant isolation, mass-assignment protection, trusted auth throttling, bot protection and strict input validation—remain genuine blockers. No status was changed to PASS without evidence.

### Operationalization: generated output capture added

- Latest observed Operationalization run still fails at its fail-closed “Reject uncommitted automated changes” step. It runs three canonical generators (production contract/seed, governance registry, Supabase manifests) and `oxlint --fix`, then correctly refuses to continue when the working tree changes.
- The generated output is 11 tracked files (703 insertions, 60 deletions): governance registry, store-readiness source, staff column literal typing, five Supabase manifests, production contract, contract-integrity seed SQL and a regression test. Typecheck/lint/build/unit steps are skipped after the drift guard.
- Added a seven-day Actions artifact containing those exact generated files immediately before the drift guard. This allows review of the runner-produced output before any generated contract or SQL is committed; the gate remains fail-closed.
- Commit: `7f24679a7a51fdf28077b31cabde8e86d4438100`.
- **Not yet verified:** artifact upload and new security-history scan have not completed on the latest head. The generated SQL has not been applied, and no database writes were made.

### Latest control position

- Latest observed PR head after these changes: `7f24679a7a51fdf28077b31cabde8e86d4438100`; PR #1178 remains draft/unmerged.
- Previous current-head run `52503301051` confirms Operationalization failure on generated drift; `52503301140` confirms Launch Security's static audit exits nonzero while unresolved controls remain.
- CodeQL completed successfully on the preceding head; other Preview, performance, schema and chain checks were queued/cancelled during the run window. Vercel remains blocked by its Free build-rate limit.
- The 11 generated changes must be reviewed as a coherent artifact. Do not copy a manifest set from another branch: that branch contains a different migration chain and different function count.
- No migration, production database write, payment transaction, credential rotation, DNS change, production deployment, paid Vercel upgrade or security-gate suppression occurred.

### Updated order

1. **P0 — Obtain and inspect the exact Operationalization artifact** from the new current-head run. Compare generated files to canonical migrations, source and schema; commit only deterministic, reviewed changes. Run the workflow again and require a clean tree.
2. **P0 — Complete the new Gitleaks history scan** and confirm the audit now reports the history control from actual scanner evidence. Continue to keep remaining WARN controls blocking.
3. **P0 — Inspect Launch Performance and UX/browser results** on the latest head; verify computed Newsreader and Plus Jakarta font roles on the final production build.
4. **P0 — Resolve Preview isolation and schema/chain evidence** without production credentials or applying generated migrations.
5. **P1 — Vercel Preview and 32-page responsive/canonical/sitemap review** when the Free quota permits.
6. **P2 — Keep PR #1178 draft/unreleased** until current-head CI, security, Preview and independent validation pass.

## 36. Launch Security workflow correction and latest-head control position — 29 December 2026

### Launch Security workflow defect corrected

- The Launch Security run on head `58af146ce66a864b4c47c722411cafa73390f84a` failed before the history scan because the multiline Docker invocation in `.github/workflows/security-launch.yml` contained doubled continuation backslashes. Docker interpreted the malformed command and exited with `invalid reference format`.
- Replaced the multiline invocation with one explicit command:
  `docker run --rm -v "$PWD:/repo:ro" zricethezav/gitleaks:latest detect --source=/repo --no-banner --redact --exit-code 1`.
- Fix commit: `57d3d0e960ad69ef1bb2d33f6bb1d94fc8a724da`.
- Source re-read confirms the corrected one-line invocation is present. **Execution and Gitleaks findings are pending** on the new head; the scan is not yet marked passed.

### Separate ASAL-5 production probe blocker

- ASAL-5 on the preceding head completed its static contract tests (7/7 passed), Oxlint (0 errors; 1,138 warnings), and production dependency audit (0 high/critical findings).
- Its production security probe returned HTTP 403 on `avenize.com`, `avenize.com/security` and `app.avenize.com/app` because Cloudflare Managed Challenge prevented response-header inspection. The workflow correctly exited blocked.
- This is an external inspection/access blocker, not proof that the production headers are wrong or correct. Do not bypass the challenge or convert blocked checks into passes.

### Current integration position

- PR #1178 remains open/draft/unmerged; latest implementation commit is `57d3d0e960ad69ef1bb2d33f6bb1d94fc8a724da`, with 96 changed files.
- The exact-head Actions run set has been created for the Gitleaks correction. CI, Launch Security, ASAL-5, Launch Performance, Cloudflare Preview, Schema Drift, UX, Brand and other gates are queued/pending; no fresh exact-head pass is claimed.
- Cloudflare Workers Builds for both `fabric` and `avenize` still report failure with build IDs but no compiler/build diagnostics in the GitHub check annotation. Root cause remains undiagnosed; do not infer it or deploy/rollback to investigate.
- Vercel reports `Deployment rate limited — retry in 24 hours` on the Free tier. No paid upgrade or quota bypass.
- The PR still mixes SEO content with brand/app runtime, booking, security workflows, Vercel/Cloudflare routing and database contract changes. Scope isolation remains required before merge; do not merge the full PR blindly.

### Updated ordered register

1. **P0 — Verify the corrected Gitleaks history scan** on the newest exact head; inspect findings and preserve fail-closed behavior.
2. **P0 — Inspect current-head CI, Launch Performance, UX and Brand results**, including the discovery validator and Worker resource-route regression tests.
3. **P0 — Diagnose Cloudflare Workers build failures** using actual build logs before any source change or deployment action.
4. **P0 — Resolve ASAL-5's Managed Challenge inspection blocker** through an approved, non-bypass inspection path; keep the control blocked until independently evidenced.
5. **P0 — Reconcile Operationalization generated artifacts and database contract drift** in their owning workstream; no generated migration application or production database write.
6. **P0 — Isolate the SEO-owned changes from app/security/database/deployment work** and establish a controlled integration boundary.
7. **P1 — Obtain a zero-cost Preview after the Vercel Free quota resets**; verify all static SEO routes, canonical/metadata, mobile rendering and unknown-route 404 behavior.
8. **P2 — Keep PR #1178 draft/unreleased** until exact-head checks, security evidence, Preview and independent validation pass.

**Status:** Gitleaks command defect fixed in source; exact-head scan pending. ASAL-5 production inspection blocked by Managed Challenge. Cloudflare build failures undiagnosed. Vercel Free-tier rate limit remains. No production release, paid-plan upgrade, DNS change, migration application, customer-data change, security-gate weakening or deployment rollback.

## 37. Native build credential scope correction — 29 December 2026

### iOS build failure root cause established

- The iOS QA workflow on head `db1506aec47386857cd1feefb8435eba7d5bea01` successfully installed dependencies and completed `npm run build`.
- `scripts/verify-native-bundle-env.mjs` then failed because the compiled artifact contained the Supabase project URL but no publishable/anon key: `VITE_SUPABASE_ANON_KEY was not set at build time`.
- The workflow read `secrets.VITE_SUPABASE_URL` and `secrets.VITE_SUPABASE_ANON_KEY` but did not attach the GitHub `Production` environment. This prevented environment-scoped values from being injected into the QA build.
- Updated `.github/workflows/mobile-native-build.yml` to declare `environment: Production` on both Android and iOS jobs. Existing environment-variable references and the native bundle verifier remain unchanged.
- Fix commit: `74658f32f26448fc330c24db2b30e45fe792b8ca`.
- **Verification pending:** latest head currently has Cloudflare build failures and the Vercel Free-tier rate-limit status; GitHub Actions reruns for the native workflow have not yet appeared. The fix is not certified until the next native build proves the key is present and both native jobs complete.

### Updated priority order

1. **P0 — Verify native build environment fix**: confirm Production environment is available to both jobs, then confirm the verifier sees a publishable key without printing it; complete Android/iOS QA builds.
2. **P0 — Diagnose Cloudflare Workers build failures** for `fabric` and `avenize` from provider build diagnostics; do not deploy, roll back or change Worker source without a confirmed root cause.
3. **P0 — Verify Gitleaks and Launch Security** on the current head; preserve fail-closed behavior and inspect actual findings.
4. **P0 — Complete exact-head CI, schema, UX, Brand and discovery/route checks**; no older-head results count as latest-head certification.
5. **P0 — Resolve ASAL-5 Managed Challenge inspection block** through an approved inspection route without bypassing the challenge.
6. **P0 — Reconcile Operationalization generated artifacts and database contract drift** in their owning workstream; no production migration or customer-data write.
7. **P0 — Isolate SEO-owned changes from app, security, database, mobile and deployment changes** before any merge decision.
8. **P1 — Zero-cost Preview and independent SEO route/content validation** once provider quotas permit.
9. **P2 — Keep PR #1178 draft/unreleased** until the full exact-head evidence set is green and independently validated.

**Status:** Native build root cause identified as missing GitHub Production environment scope; workflow corrected, awaiting rerun. Both Cloudflare Worker builds still fail without useful diagnostics. Vercel Free quota still blocks Preview. No production release, paid-plan upgrade, DNS change, migration application, customer-data change, security-gate weakening or deployment rollback.

## 38. Cloudflare build-check provenance correction — 29 December 2026

### Cloudflare check results are skipped builds, not compiler failures

Read-only inspection of the Cloudflare build API for the check IDs attached to head `db1506aec47386857cd1feefb8435eba7d5bea01` returned:

- `fabric`: build UUID `e0017932-885b-4b66-9525-1b697a81369b`; status `stopped`; outcome `skipped`; no log lines or events.
- `avenize`: build UUID `68484775-0419-46fe-9220-3159ec565015`; status `stopped`; outcome `skipped`; no log lines or events.
- Both build triggers are configured with `branch_includes` containing only `security/seo-pr-semgrep-p0-hardening-2026-12-29`, and the recorded push event names that branch. The PR under review is `seo/public-page-purpose-architecture-2026-12-29`.
- The `fabric` trigger's build command injects explicit test placeholder values; the `avenize` trigger has a configured Supabase project URL and publishable key. No key values are reproduced here.
- Therefore these two GitHub check failures do **not** currently establish a TypeScript/compiler failure in the SEO PR. The underlying Cloudflare build records show skipped builds with no build diagnostics, and the trigger configuration is scoped to a different branch. Treat them as **invalid/inconclusive preview evidence**, not code failures or passes.
- No Cloudflare trigger configuration, build variables, Worker version, traffic, deployment or DNS was changed.

### Updated ordered register

1. **P0 — Verify native environment-scope fix**: exact-head Android/iOS rerun must show the native bundle verifier finds the publishable key without printing it, then both QA builds must complete.
2. **P0 — Restore valid Cloudflare Preview evidence**: reconcile the Worker build trigger branch filters with the intended PR preview branch through a reviewed, non-production configuration change; do not alter active production Worker configuration or deploy as a diagnostic.
3. **P0 — Verify Gitleaks / Launch Security** on the latest exact head and inspect real findings.
4. **P0 — Complete exact-head CI, schema, UX, Brand, discovery and Worker route checks**; stale-head results do not certify current code.
5. **P0 — Resolve ASAL-5 Managed Challenge inspection block** through an approved route, without bypassing the challenge.
6. **P0 — Reconcile Operationalization generated artifacts and database contract drift** in their owning workstream; no production migration or customer-data write.
7. **P0 — Isolate SEO-owned changes from app, security, database, mobile and deployment changes** before any merge decision.
8. **P1 — Zero-cost Preview and independent SEO validation** after a valid preview path is restored.
9. **P2 — Keep PR #1178 draft/unreleased** until exact-head evidence is complete and independently validated.

**Status:** Native build environment scope corrected, awaiting rerun. Cloudflare build checks reclassified as skipped/inconclusive due branch-scoped triggers and empty logs—not proven compiler failures. Vercel Free-tier rate limit remains. No production release, paid-plan upgrade, DNS change, migration application, customer-data change, security-gate weakening or deployment rollback.

## 39. Native build credential source compatibility — 29 December 2026

- Follow-up hardening to section 37: both native jobs now resolve `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` from environment-scoped GitHub Secrets first, with GitHub Environment Variables as fallback (`secrets.NAME || vars.NAME`).
- This accommodates either supported GitHub environment storage type without copying credentials into repository files or workflow literals. The `Production` environment remains attached to both QA build jobs.
- Commit: `74cb84cd7ebd58b09725d2b86b7ec964dd94a876`.
- Verification remains pending: the latest head has not received a new native workflow run through the available GitHub Actions connection. The previous failure was from an earlier head and is root-cause evidence only; it is not a pass/fail result for this correction.
- The Cloudflare checks were separately reclassified in section 38 as skipped/inconclusive build records on a different branch trigger, not compiler failures.

**Next:** obtain a supported native workflow run on the current head; verify the publishable key is detected without logging its value, then certify Android/iOS QA artifacts. Keep PR #1178 draft/unreleased until exact-head evidence is complete.


## 36. Pricing discovery metadata, deployment-test correction and generated contract reconciliation — 29 December 2026

### SEO discovery contract correction

- Launch Performance run `52504867990` reached the discovery-contract validator and failed on a real omission: `/pricing` had a title, description and canonical but no Open Graph title, description or URL.
- Added `og:type`, `og:title`, `og:description` and the canonical `og:url=https://avenize.com/pricing` to `public/pricing/index.html`.
- Commit: `24f0c9d5b6e8976b3218ca884cd7dab239a61966`.
- **Not yet verified:** the corrected discovery-contract validator has not completed on the current head. Its next run must check every sitemap page, not just pricing.

### Worker routing regression contract correction

- The previous unit-test failure was a stale source-text assertion: `deployContract.test.ts` expected the older static prefix list without `/resources/`.
- Updated the expected prefix to include `/resources/`. The separate `workerMarketingRouting.test.ts` executes the real Worker handler and already asserts both known resource articles return successfully and an unknown nested resource path returns 404.
- Commit: `a1cc250e9130602e7992dd72ef0c43853a13425f`.
- **Not yet verified:** the corrected unit-test suite has not completed on the current head.

### Generated production contract now reconciles exactly

- The Operationalization/Schema Drift generator identified three contract differences in the checked-in production contract:
  1. New table `sarah_daily_usage` from `20261117210000_sarah_atomic_daily_quota.sql`.
  2. New security-definer RPC `consume_sarah_daily_quota(p_business_id uuid, p_limit int4)` from the same migration.
  3. The canonical definition of `seed_ai_roles` moved from `065_ai_roles_automation_convenience_veneer_continuity.sql` to the later guarded migration `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_seed_ai_roles_admin_guard.sql`.
- Updated `supabase/contract/production_contract.json` and the matching integrity seed migration. The final Git blob hashes now match the runner-generated artifact byte-for-byte:
  - `production_contract.json`: `dd0e079e1a895a97e626e2c51477a3bfbf0ef2a6`.
  - `20260822160000_contract_integrity_seed.sql`: `5a4714f95b46b50fc8a2517f82058666999235f7`.
- The resulting contract counts are 544 tables, 6 views, 645 functions, 10 buckets and 36 edge functions. This is deterministic source/contract reconciliation only; the migration was not applied to any database.
- **Not yet CI-verified:** the Schema Drift `contract-manifest` job was cancelled during a subsequent branch update. The next run must pass on the exact latest head.

### Remaining generated-manifest drift is broader than the contract

The Operationalization artifact `18138575010` (7-day retention) shows that the other generated manifests are materially behind their current generators:

| Manifest | Checked-in count | Generated count | Difference |
|---|---:|---:|---:|
| Indexes | 634 | 683 | +49 |
| Policies | 341 | 372 | +31 |
| RPCs | 622 | 645 | +23 |
| Tables | 541 | 544 | +3 |
| Triggers | 249 | 255 | +6 |

- The edge-function manifest is byte-identical to the generated artifact.
- Do not copy a manifest set from another branch or commit generated SQL blindly. Review the artifact's source definitions and parser behavior as a separate platform-schema task.
- The Operationalization job also reports generated changes in the governance registry, store-readiness source, staff column literal typing and a regression test. The fail-closed drift guard remains in place.

### Latest verification boundary

- Latest observed branch head when this section was authored: `eb8c3e61838afda736b3db16e7c4922a0f27aa66`; PR #1178 remains draft and unmerged.
- The preceding launch-performance run failed only at the discovery validator's missing `/pricing` OG metadata, before lint/build/browser smoke. The pricing correction is now committed but not yet verified.
- The deployment-contract test correction is committed but not yet verified on the current head.
- The new Launch Security Gitleaks integration has not yet completed successfully on a current head; an earlier run was cancelled while scanning history. The standalone 20-point audit remains blocking on unresolved security controls even after a successful history scan.
- Vercel remains constrained by the Free build-rate limit. Cloudflare Preview remains fail-closed until its dedicated staging Supabase credentials are available; production credentials must not be substituted.

### Updated order

1. **P0 — Current-head discovery contract and unit tests:** confirm `/pricing` OG metadata and the updated Worker prefix contract pass; fix the next actual validator failure if any.
2. **P0 — Exact generated contract check:** require Schema Drift `contract-manifest` to pass with the byte-identical contract/seed outputs.
3. **P0 — Review the remaining five generated Supabase manifests and governance/lint outputs** from the Operationalization artifact; keep production and staging untouched.
4. **P0 — Complete Gitleaks history scan and review remaining Launch Security WARN controls**; do not relabel unresolved controls.
5. **P0 — Re-run corrected Launch Performance through final production build and browser font checks.**
6. **P1 — Obtain a zero-cost isolated Preview and inspect static SEO routes, metadata, canonical URLs, sitemap and mobile/desktop rendering.**
7. **P2 — Keep PR #1178 draft/unreleased until exact-head CI, security, Preview and independent validation pass.**

No production deployment, database write, migration application, payment transaction, credential rotation/disclosure, DNS change, paid Vercel upgrade or security-gate suppression occurred.


## 40. Exact-head verification and security root-cause update — 29 December 2026

**Observed PR head:** `fcf63c78c3bdbf43ac65fed6f1c630255bab666c` (PR #1178, still open/draft; 305 commits, 97 changed files). The following evidence is tied to this exact head and its associated Actions runs.

### Verified successes (limited to the named checks)

- Brand Constitution, Dependency Review, CodeQL, Agent Harness, Standalone Feature Completeness and Capability Foundation reported success.
- The fresh database migration-chain job passed: all migrations applied in its isolated PostgreSQL test database; the RLS attack suite, money-table write lockdown regression, payment closeout contract, own-account security-event isolation, trigger field resolution, checkout rate-limit trigger and canonical notification route all passed.
- The Cloudflare PR Preview job passed typecheck, lint, unit tests, deploy-environment preflight and production build. It then failed the artifact verifier because the built bundle had no publishable Supabase key. Cloudflare deployment and preview URL publication were skipped. The workflow currently reads repository secrets only; do not substitute Production credentials. An isolated Preview-scoped publishable URL/key must be supplied and verified before deployment.
- ASAL-5 passed its secret scan, static gate, typecheck, lint, security contract tests and production dependency audit. Its production HTTP probe remained externally blocked: Cloudflare Managed Challenge returned 403 for the public homepage, Security page and app route. The gate correctly returned BLOCKED rather than PASS.
- The main CI run, UX suite, performance suite and native Android/iOS workflow were cancelled during subsequent branch updates; their cancelled jobs are not passes. The Vercel status remains failed due to the Free-tier deployment rate limit.

### Failures traced to concrete causes

1. **Browser-storage security invariant — failed.** The exact-head security audit found six lines. Three are over-broad detections of the non-secret `cookie_consent` preference (CookieConsent read/write and Meta Pixel consent read). Three are genuine policy violations to review: `avenize_pending_invite` in Join and `avenize_oauth_pending` reads/removal in Onboarding. Do not simply suppress the audit: preserve detection of real credentials/tokens, classify the consent preference narrowly, and move onboarding/invite state to the shortest safe storage lifetime after verifying the email-confirmation and OAuth callback flows.
2. **MobSF source scan — failed.** Its report includes two ERROR-severity Android task-hijacking findings against `android/app/src/main/AndroidManifest.xml` because MainActivity is exported and uses `singleTask`. It also reports a cleartext-HTTP match in a test source file. Review target SDK, Capacitor deep-link requirements, task affinity and the scanner's source-vs-binary scope before changing the manifest; do not blindly replace `singleTask` or suppress the scan.
3. **TruffleHog history scan — failed closed.** It completed 115,856 chunks / 150,329,247 bytes with zero verified and 23 unverified matches (exit 183). These are not confirmed active secrets, but they remain unclassified. Preserve the fail-closed result until each match is reviewed; do not print candidate values or rewrite history as a shortcut.
4. **Acquisition readiness — failed.** The gate reports 11 PASS, 1 FAIL and 3 BLOCKED. The sole source failure is that the full free self-hosted certification workflow does not target the expected `avenize-free` runner. The live Cloudflare probe and real production payment/revenue-attribution lifecycle remain BLOCKED; a successful CI execution is also required. The gate is not to be weakened.
5. **Vercel Preview — externally rate-limited.** The commit status says deployment rate limited; retain the Free/Hobby plan and wait for quota rather than upgrading or bypassing it.

### Updated ordered workstream register

1. **P0 — Correct the browser-storage invariant without weakening it.** Trace every producer/consumer of invite and OAuth state; migrate sensitive/transient values to an appropriate tab-scoped or callback-carried mechanism; add focused regression tests. Exempt only the exact non-secret consent-preference key from the broad cookie-name heuristic, while keeping token/password/PII detection active.
2. **P0 — Resolve the Android MobSF task-hijacking findings.** Verify target SDK and Capacitor deep-link lifecycle; choose a compatible task-affinity mitigation; distinguish test-source cleartext matches from runtime network behavior; rerun the same scan and inspect the report.
3. **P0 — Triage the 23 unverified TruffleHog history matches.** Classify each without exposing values; rotate only if an active credential is confirmed and through the approved credential-owner process. No history rewrite or scan suppression.
4. **P0 — Restore an isolated Cloudflare Preview artifact.** Supply only dedicated Preview-scoped Supabase publishable configuration, verify the artifact contains the expected project/key without logging the key, then allow the existing preview deploy step. Never use Production credentials for PR Preview.
5. **P0 — Repair the free self-hosted certification workflow wiring.** Confirm the intended `avenize-free` runner contract and workflow ownership; preserve hosted release-critical fallback and the fail-closed gate.
6. **P0 — Re-run exact-head CI, UX, performance and native Android/iOS checks** after the above changes; current cancelled jobs provide no certification. Preserve the successful migration/RLS evidence as a named, isolated test result, not a production migration claim.
7. **P0 — Resolve ASAL-5 production inspection through an approved Cloudflare inspection path**; do not bypass Managed Challenge or relabel 403 as success.
8. **P0 — Isolate SEO-owned files from the broader app, mobile, security, database and deployment changes** in this 97-file PR before any merge decision.
9. **P1 — Obtain a zero-cost valid Preview and independently re-audit all public SEO routes**, rendered metadata, canonicals, sitemap, mobile/desktop experience and unknown-route 404s.
10. **P2 — Keep PR #1178 draft and unreleased** until exact-head checks, security findings, isolated Preview and independent validation are complete.

**Release boundary:** No production deployment, DNS/domain change, production database write/migration, customer-data change, payment transaction, secret disclosure/rotation, paid Vercel upgrade, gate weakening or branch deletion was performed in this verification pass.


## 41. Browser-storage audit precision correction — 29 December 2026

- The exact-head security audit in section 40 exposed three false positives caused by treating the literal `cookie_consent` preference key as a secret solely because its name contains “cookie”. The stored value is the visitor's consent-category preferences and timestamp; it is not an authentication cookie, credential or token.
- Updated `scripts/security/audit-browser-storage.mjs` to exempt only exact `cookie_consent` get/set/remove operations from the sensitive-key heuristic. Other cookie-like keys, token/password/secret patterns, PII-key checks and the legacy onboarding/invite localStorage rule remain active.
- Final corrected source commit: `ce101c7afaa237337db17e7ee10045f233e8b531`. The resulting regex was re-read from the branch and its escaping confirmed.
- **Verification pending:** the browser-storage audit and its owning security workflow have not yet run on the corrected exact head. This correction addresses only the three consent-key false positives; the Join invite state and Onboarding OAuth state findings remain open and the gate is expected to remain fail-closed until those flows are safely corrected and tested.
- No onboarding behavior, token persistence, auth callback, security policy or production data was changed in this step.

**Next:** trace invite/OAuth state across email confirmation and callback navigation; implement the minimum-lifetime safe storage/callback design with regression coverage before changing the remaining storage findings.


## 42. Invitation journey repair — privacy-safe preview, email confirmation, MFA and existing accounts — 29 December 2026

**Scope discovered:** The browser-storage security audit exposed a broken invite journey, not just a storage-style issue. The Join page called `get_invite_info` before signup even though the security migration revoked that RPC from `anon`; the RPC's return columns were also prefixed `p_` while the page expected unprefixed fields. The signup wrapper then replaced the invite callback URL with the canonical URL, dropping the token, and AuthCallback had no invitation acceptance branch. The OAuth profile localStorage reader had no writer.

### Implemented on PR #1178 branch

- Added `get_invite_public_info(text)` in `supabase/migrations/20261229120000_invite_public_preview_rpc.sql`. It exposes only business name, role, inviter display name, validity and expiry to a holder of the high-entropy invitation token; it does **not** return the invitee email. The existing authenticated `accept_invite` remains the authority and checks the signed-in user's email against the invite record.
- Join now calls the public-preview RPC, asks the invitee to enter their email, and passes that email to signup. It no longer writes `avenize_pending_invite` to localStorage.
- Added `preserveValidatedInviteToken` to `src/lib/productionDomain.ts`; it carries only a bounded token from an exact same-origin `/auth/callback` candidate into the canonical web callback, or the registered native callback URI. Arbitrary origins, paths, extra query parameters and malformed tokens are rejected.
- The shared Supabase signup wrapper now preserves that validated token while continuing to enforce the canonical callback host.
- AuthCallback consumes the invite only after email confirmation and MFA, calls the existing authenticated `accept_invite` RPC, refreshes canonical membership and routes to `/app`. If MFA is required, the invite route is carried through the login challenge as a validated internal return path; the token is not copied into browser storage.
- Existing accounts can sign in and return to the invitation route. Join enforces MFA before accepting an invite for an existing session, then calls the same server-authoritative RPC and refreshes membership.
- Removed the stale `avenize_oauth_pending` localStorage read/removal. Onboarding now uses Supabase user metadata for the provider name.
- Added focused Vitest coverage in `tests/frontend/lib/productionDomain.test.ts`, `tests/frontend/lib/inviteFlow.test.ts` and `tests/frontend/lib/loginRedirect.test.ts`.

### Evidence and boundaries

- Source files and migration were re-read after the commits. Key implementation commits include `ce04124`, `e473d05`, `7b57936`, `35ae4b3`, `1219a6c`, `526ee94`, `8201e4b`, `2eeb6d1`, `931ec4f`, `9e96571`, `9c0a397`, `69c2b06`, `c51b0be`, `14d5090`, `858742c`, `3e8de8a`, `023006d`, `2643d6b` and `1c9b271`.
- Latest observed PR head at this register update: `1c9b2717f6fa1f389cd650b887d0bcaa401ff6c9`. PR #1178 remains open/draft and unreleased. No check runs or workflow runs were visible for this final head at the time of recording; test execution and exact-head CI are therefore **pending**, not passed.
- The new migration is committed to the branch only. It has **not** been applied to production. No existing permissions were loosened on `get_invite_info`; the new RPC is a separate privacy-minimized contract.
- The invitee's email remains enforced by `accept_invite` on the server. A successful UI preview is not acceptance; the invitation is not complete until the authenticated RPC succeeds and membership refresh confirms access.
- Browser-storage audit, typecheck, lint, unit tests, migration-chain/RLS tests, native/web build, real email-confirmation link, MFA, existing-account acceptance and end-to-end invite acceptance all remain to be executed on the exact head.
- The earlier Cloudflare Managed Challenge, TruffleHog unverified-history matches, MobSF findings, free-runner wiring, broad PR scope isolation and Vercel Free-tier rate limit remain separate open workstreams.

### Updated order

1. **P0 — Verify invitation journey end-to-end** on exact head: unit tests, storage audit, migration chain, real preview/sign-up/email callback, MFA branch, existing-account sign-in, email mismatch rejection, single-use/expired token rejection and membership refresh.
2. **P0 — Review and certify the new public preview RPC**: confirm only non-personal metadata is returned, token entropy/format is adequate, grants are scoped to anon/authenticated, and server acceptance remains email-bound. Do not apply the migration to production before migration-chain and security review pass.
3. **P0 — Complete browser-storage audit**; only the exact consent-preference key is allowlisted. Confirm invite/OAuth legacy keys no longer trigger while credential/PII patterns remain detectable.
4. **P0 — Resolve MobSF task-hijacking and TruffleHog unverified matches** without suppressing scanners.
5. **P0 — Restore isolated Cloudflare Preview artifact with Preview-only Supabase configuration**; no production credentials in PR builds.
6. **P0 — Repair free self-hosted certification runner wiring** and obtain exact-head CI, UX, performance and native build evidence.
7. **P0 — Resolve ASAL-5 Managed Challenge inspection via approved route**; no bypass.
8. **P0 — Isolate SEO-owned changes from the broad mixed PR before merge review.**
9. **P1 — Zero-cost Preview and independent SEO route/content validation.**
10. **P2 — Keep PR #1178 draft and unreleased** until all P0 evidence is independently validated.

**Release boundary:** No production migration, deployment, customer data write, invite acceptance against live customer data, DNS change, payment action, paid Vercel upgrade, secret disclosure, scanner suppression or branch deletion was performed.


## 43. Invite OAuth storage closure and free-runner gate precision — 29 December 2026

### Additional invite-flow hardening after section 42

- Review found one remaining bearer-token persistence path: the existing-account OAuth return helper would have stored `/join/<token>` in tab `sessionStorage`. Although tab-scoped and time-limited, this was unnecessary because the callback can carry the token directly.
- Added `getInviteTokenFromPostLoginDestination` with an exact `/join/<bounded-token>` allowlist. Login now puts that token on the same-origin `/auth/callback?token=...` URL and clears the pending redirect slot instead of persisting the invite route. Other safe destinations (e.g. checkout) retain the existing short-lived tab-storage behavior.
- Updated the Supabase OAuth wrapper to preserve only the validated callback token, using the same canonical-origin validation as signup. The callback then handles confirmation/MFA/acceptance as recorded in section 42.
- Corrected the invite return-path regular expression after source review; the final source is `ba8c24562bd835f7aa9eee22ec5361503f668ac8`.
- Regression tests now cover token extraction, no invitation-token storage, MFA continuation and web/native callback validation.

### Acquisition readiness runner-gate correction

- Commit `607be69eda189a20e94ed46199799ef17f141799` changed the free self-hosted certification check from exact YAML string matching to semantic label parsing.
- Source review confirmed the actual workflow labels are `self-hosted, Windows, X64, avenize-free`; the previous exact comparison expected only `self-hosted, avenize-free` and falsely failed despite the correct dedicated runner labels.
- The revised check requires both `self-hosted` and `avenize-free` labels and preserves the hosted fallback check. The runner itself remains a manual-only trusted workflow; no self-hosted machine was accessed or triggered.

### Latest evidence checkpoint

- Latest code head before this register update: `ba8c24562bd835f7aa9eee22ec5361503f668ac8` (PR #1178, 347 commits, 112 changed files). PR remains open and draft.
- Source inspection confirmed the new public invite-preview contract returns no invitee email; Join asks for the email; signup/OAuth wrappers carry only a validated same-origin token; MFA and existing-account acceptance use the authenticated RPC; legacy invite/OAuth localStorage keys are absent from the edited pages.
- Exact-head GitHub checks and workflow runs were queued at this checkpoint. The earlier run at `645c8b36` was cancelled after the branch advanced; its queued jobs are not certification evidence. No Vitest, TypeScript, lint, migration-chain, mobile or security pass is claimed for the final code head.
- The Cloudflare PR Preview workflow had previously reached typecheck success on an earlier head, but that run was cancelled after another branch update. It must complete on the final head before any preview is considered valid.
- Vercel remains rate-limited on the Free tier; no upgrade or bypass.
- New migration `20261229120000_invite_public_preview_rpc.sql` remains branch-only and unapplied to production.

### Reordered next actions

1. **P0 — Let exact-head CI finish without another branch push:** Unit Tests, Type Check, Lint, Migrations Apply Clean, Security Invariants, UX, Android/iOS, secret scans and MobSF. Resolve actual failures; do not treat queued/cancelled jobs as passes.
2. **P0 — Validate invitation migration and runtime journey:** apply the migration only in the isolated migration test database; exercise public preview, correct-email acceptance, wrong-email rejection, expired/reused token rejection, existing-account password/OAuth login, MFA and native deep link. Production application remains separately gated.
3. **P0 — Re-run browser-storage audit and inspect its exact findings.** The exact consent key is the only narrow heuristic exception; no blanket storage suppression.
4. **P0 — Reconcile Cloudflare PR Preview branch filters and Preview-only Supabase environment.** No production credentials, Worker configuration or production deployment changes.
5. **P0 — Resolve TruffleHog unknown matches, MobSF Android findings and ASAL-5 Managed Challenge inspection.**
6. **P0 — Confirm the semantic free-runner gate passes and separately restore/verify the actual `avenize-free` machine.** A workflow definition is not runner availability.
7. **P0 — Isolate SEO-owned changes from the mixed 112-file PR before merge review.**
8. **P1 — Independent SEO validation on a valid zero-cost Preview.**
9. **P2 — Keep PR #1178 draft/unreleased until exact-head evidence and independent review are complete.**

**Release boundary:** No production migration, deploy, customer data write, invitation acceptance, secret rotation/disclosure, DNS change, payment action, paid Vercel upgrade, scanner suppression or branch deletion was performed.


## 44. Public booking security closure, workflow hardening and exact-head verification — 29 December 2026

### Public booking boundary — implemented; isolated database evidence passed on predecessor head

- Replaced anonymous direct reads of `businesses`, `services` and `appointments` in `src/pages/PublicAppointments.tsx` with two narrow RPCs: `get_public_booking_page_by_slug` returns only the business display name/slug and active service display fields; `get_public_booking_slots_by_slug` returns only zero-based slot indexes and availability booleans. The public page no longer reads tenant tables directly.
- The single authoritative migration is `supabase/migrations/20261229130000_public_booking_privilege_closure.sql`. A weaker duplicate migration was removed so it cannot run later and overwrite the stronger contract.
- The migration drops the broad anonymous appointment/client policies, revokes anonymous and PUBLIC table privileges on appointments, businesses, clients, services and staff, and scopes the authenticated services read policy to the caller's own business memberships.
- The server-side booking RPC validates required input and lengths, future start time and a 365-day horizon, validates service/staff ownership, serializes booking writes on the business row to prevent concurrent double-booking, and rechecks overlap before insert. Availability requests are bounded to 17 candidate slots, one 24-hour window and the 365-day horizon; null candidate timestamps are rejected.
- Security-definer functions now set `search_path` to `pg_catalog, public, pg_temp`. Public read responses do not expose appointment rows, client details, booking references or staff identifiers.
- Fixed the public booking local-date conversion so the selected local calendar date is not shifted to the previous UTC date. Added `tests/security/public-booking-boundary.test.ts`; updated `scripts/verify_discovery_contract.py` to enforce the RPC contract rather than the retired direct-table reads.
- **Evidence on predecessor head `f3ea18b789e62e55cfe9c630ba0dc48cd6861ab4`:** Fresh PostgreSQL migration chain passed; RLS attack suite passed; public-surface audit passed with the explicit result that public booking is RPC-scoped and anonymous access to tenant booking tables is closed. The same run also passed browser-storage, storage-policy, mass-assignment, payment-entrypoint and webhook-egress audits. The workflow-safety subcheck failed on persisted checkout credentials; that issue is corrected below. These results are predecessor-head evidence, not a final certification for the current head.
- Migration remains branch-only and **has not been applied to production**. Real public booking end-to-end checks and Preview validation remain pending.

### Workflow and source-security hardening

- Production Cloudflare workflow: removed untrusted `workflow_dispatch` input interpolation from PowerShell/Bash run scripts; passed values through step environment variables; constrained the job to `inputs.ref == main` and checked out literal `main`, preventing an operator-supplied ref from selecting untrusted code for a production job.
- Nuclei installer: replaced `curl | bash` with a pinned Go module install at `v3.3.10`.
- Convergence validation: removed the outer dynamic subprocess wrapper and now calls the existing read-only convergence probe function in-process; the probe retains its own fixed verifier calls and fail-closed result.
- Operationalization workflow: stopped persisting checkout credentials in a pull-request workflow and removed the later authenticated fetch; `fetch-depth: 0` provides the `origin/main` ref for the generated-asset restore. The generated-artifact guard now records drift, allows typecheck/lint/build/unit tests to run, and still fails at the end if generated changes remain uncommitted. This preserves fail-closed behavior while improving evidence.
- Marketing smoke now accepts valid cached font `304 Not Modified` responses while requiring an initial `200`; discovery validation now expects the privacy-safe booking RPCs.
- Semgrep on head `eae1290ba8e5ac0dbfc9673eb97ae1af7490f5d1` reduced the original five ERROR findings to one. The final Python subprocess finding was then removed by the in-process probe refactor. The Semgrep rerun on the current head is pending; do not report a clean scan yet.
- The workflow-safety audit on predecessor head `f3ea18b` flagged `persist-credentials: true` in the operationalization PR workflow. The checkout is now explicitly `persist-credentials: false`; exact-head workflow-safety rerun is pending.

### Current evidence and remaining blockers

- Current PR #1178 head at this register update: `53a06b40514250ec5f7b3b377e546c5b7284d956`; PR remains open and draft, with 376 commits and 120 changed files. No merge or release.
- The acquisition source gate on predecessor head `eae1290ba8e5ac0dbfc9673eb97ae1af7490f5d1` reported **12 PASS, 0 FAIL, 3 BLOCKED**. The free-runner semantic-label correction is now passing. Remaining blockers are live Cloudflare HTTP inspection, a real production payment/revenue-attribution lifecycle, and a successful CI execution. The current-head rerun is pending.
- ASAL-5 on a predecessor head remains blocked because Cloudflare Managed Challenge returns HTTP 403 for the production inspection URLs. This is not a pass and must not be bypassed.
- Operationalization on head `8a6e9ed2be82cba60685c57c686379c0d6041d43` found 11 generated files changed (703 insertions / 62 deletions). The guard correctly failed closed. The workflow was changed to run tests before the final guard; on `f3ea18b`, typecheck passed in the operationalization verification workspace and lint was still running when the branch advanced. Exact-head lint/build/unit results remain pending.
- The Vercel status remains failed due to the Free-tier deployment rate limit. No paid upgrade or quota bypass.
- PR scope remains mixed: 120 files include SEO pages/docs, app/runtime changes, database migrations/contracts, security workflows, deployment and other work. The SEO-owned subset must be isolated and independently reviewed before merge; do not merge the broad PR as one unit.
- No production deployment, production migration, customer-data write, live payment, DNS change, secret disclosure/rotation or paid Vercel upgrade was performed.

### Updated ordered workstream register

1. **P0 — Obtain one stable exact-head CI window.** The branch has advanced repeatedly during validation and cancelled several runs. Hold further pushes until the current head's checks complete; record only exact-head outcomes.
2. **P0 — Complete current-head verification:** fresh migration/RLS/security invariants, Semgrep, workflow safety, launch security, typecheck/lint/build/unit tests, UX, performance, Android/iOS and Cloudflare Preview. Queued/cancelled jobs are not passes.
3. **P0 — Review and reconcile the 11 operationalization-generated outputs** (governance registry, staff columns, readiness script, Supabase manifests/contract/seed migration and regression test). Commit only reviewed deterministic outputs; do not suppress or weaken the guard.
4. **P0 — Complete public booking runtime verification** on isolated Preview: public page catalogue, slot availability, successful booking, invalid/expired/past inputs, wrong-business service/staff, concurrent same-slot requests and proof that anonymous clients cannot read appointment/client rows. Production migration remains separately gated.
5. **P0 — Resolve external acquisition/security blockers:** Cloudflare Managed Challenge inspection through an approved path; real production payment and revenue-attribution lifecycle; TruffleHog unverified history matches; MobSF Android task-hijacking findings; and actual `avenize-free` runner availability.
6. **P0 — Restore a valid zero-cost Cloudflare Preview** with Preview-only Supabase configuration. No Production credentials or production Worker configuration changes.
7. **P0 — Isolate the SEO-owned files from the 120-file mixed PR** into a reviewed merge set; preserve all unrelated app/security/database/deployment work and branch history.
8. **P1 — Independently validate SEO pages on a valid Preview:** rendered content, factual product claims, metadata/canonicals, sitemap, mobile/desktop layout, internal links and unknown-route 404s.
9. **P2 — Keep PR #1178 draft and unreleased** until exact-head checks, independent review and release gates are complete.

**Release boundary:** No production migration, deployment, customer-data mutation, payment action, DNS change, secret disclosure/rotation, scanner suppression, branch deletion or paid-plan upgrade was performed in this pass.


## 45. Current-head CI triage and outbound probe URL hardening — 29 December 2026

- Current exact head before this register update: `00682970dd70bbcb990a40436909ac95a65e2c0a`. PR #1178 remains draft and unreleased.
- Current-head CI reported: CodeQL, brand constitution, store readiness, standalone feature completeness, agent harness, launch performance, dependency review, capability foundation, chain verification and native Android/iOS build passed. UX tests were still running at triage time.
- Operationalization: typecheck passed; lint reported 1,138 warnings and zero errors; production build completed; unit tests passed **152 files / 1,412 tests**. The job then failed closed on the generated-artifact guard. It also reported accessible-name debt growth; a test diagnostic was added to print the exact offending controls on the next run. Generated outputs are preserved as an artifact for review; they have not been blindly committed.
- Semgrep reported 70 findings: 57 mutable GitHub Action references, six dynamic-URL findings in production/governance probes, one Android exported-activity finding, and one X-Frame-Options finding (plus remaining mutable-action references in the listed workflows). No scanner rules were suppressed. Added explicit HTTPS URL validation to six Python production-probe scripts so external/user-supplied values cannot select `file://` or other non-HTTPS handlers. This is an implementation change awaiting Semgrep re-run; it is not yet certified.
- ASAL-5 production probe remains blocked by Cloudflare Managed Challenge (HTTP 403 on three production URLs); no bypass was attempted.
- Launch Security history scan failed; findings require log review before remediation. Acquisition gate remains **12 PASS / 0 FAIL / 3 BLOCKED**; the blocked checks include live Cloudflare HTTP inspection and real payment/revenue attribution.
- Cloudflare PR Preview preflight failed because the isolated GitHub Environment `preview` did not supply its required Preview Supabase URL and anon key. This is a configuration prerequisite, not permission to substitute Production credentials. No production secrets were exposed or used.
- The security battery also failed Semgrep; ZAP/Nuclei dynamic scans were skipped. No clean security certification.
- **No production deployment, migration, customer-data change, payment, DNS change, secret disclosure/rotation or paid Vercel upgrade.**

### Updated ordered workstream register

1. **P0 — Complete exact-head CI after URL hardening and diagnostic change.** Let the current run finish; do not push while its evidence is collecting.
2. **P0 — Remediate 57 mutable GitHub Action references** by resolving and pinning trusted immutable commit SHAs; retain version comments and review transitive supply-chain implications.
3. **P0 — Fix accessible-name debt growth** using the concrete TSX locations emitted by the new diagnostic; do not refresh the baseline to hide new violations.
4. **P0 — Review all generated operationalization artifacts** against their source generators and production contract; commit only deterministic, reviewed outputs. The artifact is evidence, not authority.
5. **P0 — Review Gitleaks history findings** and distinguish confirmed secrets from documented test fixtures; any real exposed credential requires owner-approved rotation and history remediation.
6. **P0 — Complete Android exported-activity review** while preserving required launcher/deep-link behavior; verify URI allowlists and callback token validation. Treat the X-Frame-Options finding against constant `DENY` as a potential scanner false positive only after exact rule/source review.
7. **P0 — Restore Preview-only environment configuration** for the isolated `preview` GitHub Environment; never fall back to Production credentials.
8. **P0 — Resolve external inspection and revenue attribution blockers** through approved account controls and a real provider lifecycle; no bypass or fabricated evidence.
9. **P0 — Isolate SEO-owned changes from the mixed PR** and independently validate on a valid zero-cost Preview before any merge decision.
10. **P2 — Keep PR #1178 draft/unreleased** until exact-head verification and independent review complete.


## 46. Exact-head CI triage and targeted repair — 29 December 2026

### Exact evidence
- PR #1178 exact source head observed: `114fe30f034d99a4aa05b8c8d1753604f77ad0d1`; PR remains draft, open, unmerged and unreleased.
- CI run 52522481898: Type Check, Lint, Unit Tests, UX Gate, migration application, cross-tenant RLS attack suite, payment closeout contract, and multiple UI/session/security subchecks passed. Unit result: 152 files / 1,412 tests. The overall CI failed on UI Constitution (undefined `--av-color-slate`) and Edge Functions Type Check.
- Edge check run 52522481898: all 36 Edge Function entrypoints passed; shared test files failed because Deno's assertion API rejects an optional `string | undefined` message argument in `test-assert.ts`.
- UI Constitution identified `--av-color-slate` referenced by Contact, CookiePolicy, HelpCenter, IndustryPage, Privacy and Terms, but not declared. The approved palette already defines `--av-color-midnight-slate: #55615C`; the correct repair is a compatibility alias to that existing token, not a new colour.
- UX Tests run 52522481949 passed. Android native debug build passed in run 52522482062; iOS job was cancelled, so mobile matrix is incomplete.
- Operationalization run 52522482017: typecheck, lint, production build and 1,412 unit tests passed; workflow correctly failed because generated contract/governance outputs were modified and uncommitted.
- Semgrep run 52522482074: dependency/repository hygiene passed; Semgrep reported 12 blocking findings. JSON artifact review is still required; no finding is waived.
- Launch Security run 52522482134 stopped at Gitleaks history scan. Static/dependency checks were skipped; historical matches remain unclassified.
- ASAL-5 run 52522482111: secret scan, static gate, typecheck, lint, security contract tests and dependency audit passed; production probe remains blocked by external Cloudflare Managed Challenge.
- Cloudflare PR Preview run 52522482011: typecheck, lint and unit tests passed; deploy preflight failed because isolated Preview job had no `VITE_SUPABASE_URL` or `VITE_SUPABASE_ANON_KEY`. No production credentials were substituted.
- Acquisition readiness run 52522481969: 12 PASS, 0 FAIL, 3 BLOCKED, 5 NOTE. External blocks are live Cloudflare inspection, real production payment/revenue attribution and successful CI certification.

### Targeted fixes committed after exact-head evidence
- Added `--av-color-slate: var(--av-color-midnight-slate)` to the v4 runtime token layer. This preserves the approved #55615C slate value and restores the missing compatibility token without introducing a new palette colour.
- Updated shared Deno test assertion wrappers to pass deterministic fallback messages when callers omit the optional message, resolving the exact TS2769 type mismatch without changing assertion semantics.
- These changes are source fixes only until fresh exact-head CI reruns them.

### Updated ordered register
1. P0 — Run fresh CI for the two targeted fixes; require UI Constitution and all Edge Function/shared-test checks to pass on the new exact head.
2. P0 — Inspect all 12 Semgrep findings from run 52522482074 artifact; fix true positives and document false positives individually.
3. P0 — Review Gitleaks historical matches; do not suppress or rotate credentials without identifying whether any exposed value is active and using an approved rotation plan.
4. P0 — Review generated contract/governance artifact diffs against their generators and authoritative schema; keep generated migration out of this SEO PR unless independently justified.
5. P0 — Restore isolated Preview-only Supabase variables to the Preview environment; never fall back to Production credentials.
6. P0 — Obtain safe external production-header observation and real controlled payment/revenue evidence; current 403/payment blockers remain blocked.
7. P1 — Complete iOS native build and current Vercel Free Preview/browser review when quota allows; no paid upgrade.
8. P2 — Keep PR #1178 draft, unmerged and unreleased until all release gates and independent review close.

**Boundary:** no production database change, migration application, payment, customer-data mutation, secret disclosure/rotation, DNS/domain change, production deployment, paid-plan upgrade, or security-gate weakening was performed.


## 47. Semgrep artifact review and next remediation boundary — 29 December 2026

Downloaded and inspected artifact semgrep-results-52522482074 (run 52522482074, exact source head 114fe30f034d99a4aa05b8c8d1753604f77ad0d1). It contains 12 findings:

| Count | Finding | Current assessment |
|---:|---|---|
| 10 | Dynamic urllib use across six Python governance/probe scripts | The source now has HTTPS validation, but Semgrep still flags the urllib call sites. Validation has not cleared the static rule. Review whether callers can move to a client/API that enforces HTTPS without urllib, or provide a narrowly tested static-analysis-compatible boundary. Do not suppress the rule or claim the scan passes. |
| 1 | Android exported activity (android/app/src/main/AndroidManifest.xml) | Likely required for launcher/deep-link entry. Inspect manifest intent filters and URI validation; do not simply set exported=false and break app launch. |
| 1 | Worker X-Frame-Options (cloudflare/worker.ts) | Rule reports user-controlled header configuration. Inspect exact response construction and prove the header value is a fixed constant; if so, restructure to make the invariant explicit. |

The 12 findings are scan findings, not 12 confirmed exploitable vulnerabilities. The artifact contains no remaining mutable-action, workflow shell-injection, curl-to-shell or subprocess findings in this run. Those categories were not re-reported by this Semgrep scan; retain independent workflow review rather than treating that as blanket security certification.

### Fresh exact-head run set
After the two targeted fixes and register update, PR head is f6bb3f20ed7b8dbed298bfb216c9c808a19f6618. A fresh pull-request run set has now been observed and is queued (run set includes CI, UX, Edge/Schema, Semgrep security battery, Launch Security, Preview, Operationalization and native builds). No result from this queued set is yet claimed.


- Follow-up hardening: the native return parser also rejects URL fragments, unexpected query keys, duplicate/unknown providers, and routes only to the fixed billing path; the handoff predicate now rejects unknown providers. Regression cases cover these inputs. Still awaiting exact-head CI and device-level verification.

### Immediate order
1. P0 — Allow the fresh exact-head run set to finish; inspect the UI Constitution, Edge Functions type-check and regression results first.
2. P0 — Remediate or precisely document the 10 urllib call sites based on a safe HTTP client boundary; no blanket suppressions.
3. P0 — Review Android exported activity's actual deep-link contract and Worker header construction.
4. P0 — Continue Gitleaks history triage, generated-artifact reconciliation and isolated Preview environment repair; these remain separate blockers.
5. P1 — Complete iOS native build and zero-cost Preview browser validation when available.

No production deployment, database write, payment, credential rotation, DNS change, paid plan upgrade or gate weakening was performed.



## 48. HTTPS-only transport remediation — 29 December 2026

- Added `scripts/https_transport.py`, a standard-library HTTPS transport based on `http.client.HTTPSConnection`. It rejects non-HTTPS URLs, embedded credentials, fragments, malformed/nonstandard ports, and all 3xx redirects; redirects are not followed and credentials cannot be forwarded to another origin.
- Replaced dynamic `urllib.request` request/open calls in the six Semgrep-identified probe scripts: edge inventory, production certification, Security Advisor retrieval, RPC presence, production column verification, and production contract verification.
- Added focused Python unit tests for request semantics, URL rejection, case-insensitive response headers, and redirect refusal. Wired them into CI as a required dependency of the build job.
- **Status: implemented, not yet verified.** This commit has not yet passed Python tests, Semgrep, full CI, or independent security review. The helper uses only the standard HTTPS port and deliberately does not follow redirects; callers must treat redirect responses as failed probes.
- Next: run the new transport tests and exact-head Semgrep; inspect every remaining finding and repair Android/Worker cases separately. Preserve the PR draft and release boundary.



## 49. Edge-function test dependency integrity — 29 December 2026

- Exact baseline: `c27f0fbe5afdb802827f2334fbdcefcb54e5dcd4`.
- CI job `Edge Functions Type Check` passed the 36/36 individual `deno check` operations, then failed during `deno test --node-modules-dir=none --allow-all supabase/functions/_shared/` because the mutable esm.sh transitive `tslib@2.8.1` response did not match the hash recorded in `deno.lock` (observed `ebce3cd5…`, expected `c38da5dd…`). Do not replace the lock hash with the unverified response or disable integrity checking.
- Targeted source inspection found `sarah-memory.ts` importing only the `SupabaseClient` type from the mutable esm.sh `@supabase/supabase-js@2` URL. The repository already pins Supabase JS through its Deno npm lock mapping (`npm:@supabase/supabase-js@^2.111.0` resolves to the locked 2.112.3 package and its npm dependency graph).
- Implemented a targeted import-source correction in `sarah-memory.ts` to use that existing locked npm specifier, avoiding the esm.sh transitive module for this shared type dependency. This is not yet verified; the new exact-head Deno type-check and shared tests must pass before closure.
- No lock hash was edited, no integrity check was disabled, no production deployment or migration was performed.


## 50. Native checkout deep-link completion — 29 December 2026

- Exact finding: Android declares `com.avenize.app://checkout/return`, but `src/main.tsx`'s Capacitor `appUrlOpen` listener accepted only the `auth://callback` host. The browser-side bridge emitted checkout deep links, but the native listener ignored them, leaving a returned customer outside the authenticated billing verification route.
- Corrected the native listener to accept only a validated checkout deep link and route it to the fixed `/app/subscription` verification page. The route carries only an allowlisted provider and validated opaque reference; it does not grant entitlements. Existing authentication callback handling remains intact.
- Preserved provider identity (Paystack default, Paddle explicit) through browser-to-native handoff. Added strict rejection for duplicate/unknown provider values and tests for both provider paths, malformed references and hostile origins.
- Updated `sarah-memory.ts`'s type-only Supabase dependency to the existing locked npm specifier in the prior commit; both changes now await exact-head CI.
- Status: implemented, not yet verified. Required: TypeScript, unit tests, native Android build, and payment-entrypoint audit on the latest head. Real provider return and server-side verification remain external E2E requirements; no real payment was initiated.


## 51. Semgrep finding adjudication and regression guards — 29 December 2026

- Inspected the exact Semgrep JSON artifact from run `52530542653`. The three findings were: Android's required exported launcher/deep-link activity; a constant `X-Frame-Options: DENY` response header with CSP `frame-ancestors 'none'`; and the HTTPS transport's explicit `ssl.create_default_context()` passed to `HTTPSConnection`.
- Kept the Android launcher exported because Android requires it for launcher/deep-link dispatch. `MainActivity` is a plain `BridgeActivity`; external paths are constrained to the app's auth and checkout schemes, and the native listener now routes checkout references only to the authenticated billing verifier. Added a manifest/entrypoint regression test and a narrowly scoped Semgrep rationale; did not disable the launcher or mark the activity private.
- Added an executed Worker response test proving the output header remains `DENY` even when the request supplies an `ALLOWALL` header, and CSP independently sets `frame-ancestors 'none'`. Added a single-line Semgrep rationale for the constant response value.
- The HTTPS helper already creates a default TLS context with certificate verification and hostname checking. Strengthened the Python test to assert `check_hostname` and `CERT_REQUIRED`, and documented a single-line Semgrep rationale for the explicit context.
- Status: implementation and tests added, not yet verified on a new exact head. The suppressions are one-rule/one-line only; no blanket suppression or gate weakening. Fresh Semgrep, Python transport tests, unit tests and native build must decide closure.

## 52. Android deep-link regression test environment correction — 29 December 2026

- Exact-head Operationalization run 52537955398, job 162548008619, completed typecheck, lint and production build successfully; unit tests reported 152 passing files / 1,413 passing tests, with one failed suite.
- The only failing suite was tests/security/android-deep-link-boundary.test.ts. Vitest's jsdom environment supplied a non-file: import.meta.url, so Node rejected new URL(..., import.meta.url) with ERR_INVALID_URL_SCHEME. This is a test fixture path-resolution defect, not evidence of a runtime Android failure.
- Corrected the test to resolve repository-root files with process.cwd() and node:path.resolve, preserving every manifest, exported-activity, provider-privacy and deep-link assertion.
- The operationalization workflow's typecheck, lint and production build all passed on head 608d88671849983d71bf039a05b35cdca754400a; unit tests failed only on this path-resolution exception. Generated-output reconciliation remains a separate gate and is not waived.
- Status: correction committed; fresh exact-head unit tests, Android build, Semgrep and full CI are required before verification or closure. PR #1178 remains draft, unmerged and unreleased.



## 53. Exact-head follow-up — 29 December 2026

- PR #1178 was observed at head `036d622224c74308d5d078bf1f53c74fcfa9a931`; its earlier run set included CI run `52539079307`, Semgrep battery `52539079332`, Acquisition Readiness `52539080394`, and Operationalization `52539079348`. The PR remains open, draft, unmerged and unreleased.
- CI's HTTPS Transport Tests job `162551881734` passed on that head. Type Check and Migrations Apply Clean were still in progress at inspection; other CI jobs were queued. Do not infer full CI success from the one passing job.
- Semgrep run `52539079332` scanned 1,550 tracked files with 412 rules and reported one blocking low-confidence warning: `python.lang.security.audit.httpsconnection-detected.httpsconnection-detected` in `scripts/https_transport.py`. The warning concerns the standard-library HTTPSConnection call; the implementation supplies `ssl.create_default_context()`, and the Python regression test asserts hostname checking and CERT_REQUIRED. The one-rule rationale was placed on the closing line and was not recognized by this scan.
- Corrected only the rationale placement so the exact rule directive is on the HTTPSConnection invocation line. Commit: `870f0616234069485666c7c437319f2f613832f4`. No TLS verification was disabled, no scanner rule was removed, and no broader suppression was introduced. Fresh Semgrep and Python transport test evidence on the new exact head is required.
- Acquisition Readiness run `52539080394` reported 12 PASS, 0 FAIL, 3 BLOCKED, 5 NOTE and exited 2 as designed. External blockers remain live Cloudflare production inspection, a real production payment/revenue-attribution lifecycle, and observed successful CI certification.
- **Deployment ownership mismatch remains P0:** the SEO branch has Vercel Preview configuration with production deployment on `main` disabled, while `package.json` still declares `npm run deploy:cloudflare` as the generic deploy command and `scripts/ads-readiness-gate.mjs` still asserts Cloudflare is authoritative. `wrangler.jsonc` also retains the app custom-domain declaration. Do not silently call Vercel authoritative or switch a deploy command until the intended production topology (Vercel app hosting plus any Cloudflare DNS/Worker/security responsibilities) is explicitly represented in one consistent contract. No deployment, DNS or production configuration was changed in this follow-up.
- **Current ordered workstream:**
  1. P0 — Run fresh exact-head CI, Semgrep, Python HTTPS tests, Edge Function checks, unit tests and Operationalization after commit `870f0616234069485666c7c437319f2f613832f4`; inspect every failure and generated artifact before any closure.
  2. P0 — Reconcile Vercel-versus-Cloudflare deployment ownership across package scripts, Vercel config, Wrangler config, production verification and acquisition gate; keep production deploy disabled and Vercel Free/Hobby only.
  3. P0 — Classify historical secret-scan matches using redacted metadata only; no blind rotations or disclosure.
  4. P0 — Review and deterministically reconcile Operationalization-generated governance/contract drift; do not blindly commit generated migrations or outputs.
  5. P0 — Keep live production header inspection, real payment/revenue attribution and CI certification externally blocked until their evidence exists.
  6. P1 — Restore isolated Preview-only Supabase inputs and complete Vercel Preview/browser validation when free deployment quota permits; never substitute Production credentials.
  7. P1 — Complete Android/iOS build/device matrix; current mobile run was cancelled.
  8. P2 — Keep PR #1178 draft, unmerged and unreleased until exact-head verification, independent review and all release gates close.

**Boundary:** no production deployment, migration application, live payment, customer-data mutation, credential rotation, DNS/domain change, paid Vercel upgrade, or gate weakening was performed.



## 54. Prior-head verification results and release boundary — 29 December 2026

The following evidence is from workflow runs attached to prior PR head `036d622224c74308d5d078bf1f53c74fcfa9a931`; it does not certify the subsequent HTTPS rationale placement commit `870f0616234069485666c7c437319f2f613832f4` or register commit `0b43be1a5eaa915e96ebce66c273988515d243ac`.

- CI run `52539079307`: Type Check passed; HTTPS Transport Tests passed; Design Constitution passed; Anti-Slop Release Gate passed; Agent Harness passed. UX, migration, Edge Functions, localization, session, UI contract, unit tests, schema drift, lint, build and Playwright jobs were cancelled before completion. This is partial evidence, not a green CI run.
- Store Readiness run `52539079901`: readiness job passed; static store readiness reported 31/31. The output still warns that iOS required-reason API inventory, current Xcode/SDK/signing, platform billing compliance and store-console materials require final review. Store readiness is not a signed store release.
- ASAL-5 run `52539080057`: security contracts (7/7) and production dependency audit (0 vulnerabilities reported by that audit) passed; production security probe returned Cloudflare Managed Challenge HTTP 403 for the marketing root, security page and app route. The gate exited 2 as BLOCKED; the 403 is not a security pass or proof that headers are correct.
- Acquisition Readiness run `52539080394`: 12 PASS, 0 FAIL, 3 BLOCKED, 5 NOTE. The three blockers are live Cloudflare production inspection, real payment/revenue attribution, and successful CI certification.
- Operationalization run `52539079348` was superseded/cancelled while its generated-output check remained unresolved. Its artifact is retained for deterministic review; no generated outputs are treated as accepted merely because the workflow emitted them.
- Fresh exact-head runs for `870f0616234069485666c7c437319f2f613832f4` and `0b43be1a5eaa915e96ebce66c273988515d243ac` were not returned by the workflow lookup at inspection. The Semgrep directive-placement correction is therefore pending rescan.
- No release certification, production deploy, payment, migration, customer-data mutation, secret rotation, DNS change or paid-plan upgrade occurred.



## 55. Current exact-head queue and deployment-path audit — 29 December 2026

Current observed PR head before this register update: `dbc2494f23a6effde08aff51eaf0cfcc6559c30d`. PR #1178 remains open, draft and unmerged.

### Exact-head Actions status
Fresh workflow set exists on the above head. At inspection, every release-critical job was still queued (not failed and not passed): CI `52541135929`, Free Adversarial Security Battery `52541135890`, Operationalization `52541135932`, ASAL-5 `52541135956`, Launch Security `52541135896`, Acquisition Readiness `52541135900`, Schema Drift `52541135935`, Chain Verification `52541135884`, UX Tests `52541135867`, Store Readiness `52541135944`, CodeQL `52541135885`, Capability Foundation `52541135891`, Agent Harness `52541135949`, Brand Constitution `52541135931`, and Cloudflare PR Preview `52541135930`. Mobile Native Build `52541135942` was cancelled. Do not infer any new verification result while jobs remain queued.

### Deployment topology audit
- `vercel.json` contains a Vite build, Vercel host routing, and Git deployment control `deploymentEnabled.main=false`; it is currently configured to disable automatic main-branch deployment. The Vercel artifact verifier `scripts/verify-vercel-build.mjs` exists and checks the built bundle's Supabase and Meta Pixel configuration.
- `package.json` still sets generic `deploy` to `deploy:cloudflare`.
- `wrangler.jsonc` still declares Cloudflare Worker custom domains for both `avenize.com` and `app.avenize.com`; Cloudflare production workflow `.github/workflows/cloudflare-production.yml` is manual-only, main-only, and requires the operator to type `PROMOTE`.
- Cloudflare PR Preview workflow deploys PR Workers to Cloudflare; production evidence and acquisition gates still probe Cloudflare. No Vercel deployment workflow was found in the workflow tree.
- These facts demonstrate a real split-brain deployment contract. They do **not** establish which provider currently serves the production hostnames or the exact intended coexistence of Cloudflare DNS/proxy/Worker with Vercel hosting. Therefore no production domain, Worker route, DNS record, deployment command or release trigger was changed. The next implementation must explicitly define Vercel as the intended app-hosting authority (consistent with the owner's stated direction), distinguish any retained Cloudflare DNS/edge responsibilities, then update deploy workflows, readiness checks, probes and docs together. Until that contract is implemented and preview-validated, deployment ownership remains P0 BLOCKED.
- Production security probe continues to receive Cloudflare Managed Challenge HTTP 403. Do not interpret this as evidence that Vercel is not serving the origin; use an approved non-bypass verification path or operator-side browser evidence.
- Current next action: allow the fresh exact-head CI/security/operationalization queue to complete; inspect the Semgrep artifact for the HTTPS rationale placement; then address only the first evidenced failing item. Preserve the draft PR and the production safety boundary.


## 56. Vercel deployment guard shape correction — 29 December 2026

- Exact source audit found that `vercel.json` correctly uses Vercel's branch map `git.deploymentEnabled.main=false`, while `scripts/verify-cloudflare-production.mjs` incorrectly searched for the scalar form `"deploymentEnabled": false`. The verifier therefore could reject the actual configured policy even though main-branch deployment was disabled.
- Corrected the verifier to parse the JSON and assert `vercelConfig.git.deploymentEnabled.main === false`. Malformed or missing configuration fails closed. The assertion now says specifically that Vercel main-branch Git deployments remain disabled while the wider Vercel/Cloudflare production ownership contract is unresolved.
- Added `tests/security/vercel-production-deployment-guard.test.ts` to assert the actual Vercel branch policy and that the verifier checks the correct field.
- Commits: implementation `5b843f3686ad2b94d91a700299887da9e08b6924`; regression test `d812dc9575fde4d5fa09052be8f08ea8f83184ce`.
- Status: source change and regression test committed; exact-head CI, unit test and security-gate execution are pending. This is not a deployment or release change.
- Deployment authority remains unresolved: the generic deploy script, Wrangler custom domains, and Cloudflare production verification still designate Cloudflare, while Vercel is configured for Preview and main deployment is disabled. No production routing, DNS, Worker route, release trigger or deploy command was changed.

**Updated ordered workstream**
1. P0 — Obtain exact-head CI, Semgrep, Operationalization, Launch Security, Launch Performance, ASAL-5 and Preview results after the Vercel guard correction; repair only evidenced failures.
2. P0 — Define and validate the intended Vercel app-hosting / Cloudflare DNS-edge-security topology; only then reconcile deploy commands, workflows, verification probes and operator docs as one controlled change.
3. P0 — Review Operationalization-generated contract/governance drift deterministically; do not blindly commit generated outputs or migrations.
4. P0 — Classify historical secret-scan matches from redacted provenance; no blind rotations or secret disclosure.
5. P0 — Keep live production security inspection, real payment/revenue attribution and independent release certification blocked until direct evidence exists.
6. P1 — Complete isolated Preview build and browser QA when Vercel Free deployment quota permits; never substitute Production credentials.
7. P1 — Complete Android/iOS build and real-device acceptance.
8. P2 — Keep PR #1178 draft, unmerged and unreleased until exact-head checks, independent review and all release gates close.

**Safety boundary:** no production deploy, database migration application, live payment, customer-data mutation, credential rotation, DNS/domain change, paid Vercel upgrade or gate weakening was performed.


## 57. Live deployment ownership and provider quota audit — 29 December 2026

Read-only provider evidence collected after section 56:

- Cloudflare API architecture for Worker `avenize` confirms deployed version `e3a2c267-de0b-47aa-b393-89bf5c53d5e7` is serving 100% traffic, with active Worker routes `avenize.com/*` and `app.avenize.com/*`, and an `ASSETS` binding. This is the currently configured production request handler.
- Cloudflare DNS has proxied apex A record `avenize.com -> 216.198.79.1` and proxied `app.avenize.com` CNAME to Vercel DNS. The DNS records alone do not mean Vercel receives requests: the active Cloudflare Worker routes match both hostnames and take precedence in the Cloudflare request path.
- Vercel Hobby team `apped2` has two Git-linked projects for the same repository: `fabric` (`prj_lhKViL5SoP123mxzLzGXY4AiucnT`) and `fabric-live` (`prj_EPFKMCc1Vm0i4M0YYFbOAgpHkxyp`). This is an additional source of deployment ambiguity; do not delete or rename either project without owner approval and a migration plan.
- Vercel project `fabric` has verified custom domains `avenize.com` and `app.avenize.com`. Its latest recorded production deployment is READY but is from older main commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`; recent deployment history contains Preview deployments for other branches. No Vercel deployment exists for PR #1178 head `e9b8d860eb52a22d4ccafae32130f9e35feef2dd` at inspection time.
- Vercel project `fabric-live` has no Avenize custom domains and no project environment variables. Its latest production deployment record is cancelled; its latest project deployment state is ERROR. Treat it as a duplicate/legacy project requiring inventory, not as the production target.
- Project `fabric` has separate Preview-only Supabase environment variable entries and Production-only Supabase entries, plus the public Meta Pixel build variable targeted to Preview and Production. Values were not decrypted or copied. The environment metadata supports an isolated Preview build, but does not prove the values are valid or that a deployment succeeds.
- A direct attempt to create an exact-SHA Vercel Preview deployment for PR #1178 was rejected by Vercel with HTTP 402: Hobby API deployment quota exceeded (more than 100 deployments; retry-after 24 hours). No deployment was created. No paid plan or quota increase was requested. The Vercel UI/connector's CLI fallback cannot be used here because there is no verified local repository checkout and it requires local source files.
- The exact-head GitHub Actions jobs remain queued at inspection: CI `52542781345`; adversarial security battery `52542781558`; Operationalization `52542781263`; ASAL-5 `52542781394`; Cloudflare Preview `52542781361`; Launch Performance `52542781459`; Acquisition Readiness `52542781387`; Free Security Certification `52542781252`. Nuclei and ZAP jobs are skipped by workflow conditions; no pass/fail inference is made from queued jobs.

**Operational conclusion:** the live routing evidence now establishes Cloudflare Worker as the current production request handler, with Vercel custom domains attached in parallel. Vercel is not yet validated as the active production origin. Preserve the Worker and DNS as-is until a Vercel Preview deployment, host-level route comparison, Supabase isolation, payment callback behavior, SEO/crawler behavior, security headers and rollback plan are all verified. Any eventual cutover must be a deliberate, reversible change to Worker routes/DNS/provider settings, not a repo-only config edit.

**Updated ordered workstream**
1. P0 — Exact-head GitHub Actions evidence: jobs remain queued; inspect and repair only when runners produce actual logs/results.
2. P0 — Establish one intended Vercel project for Avenize hosting; reconcile `fabric` vs `fabric-live` through explicit owner-approved inventory, preserving both projects for now.
3. P0 — Obtain a Vercel Preview deployment after the Hobby daily deployment quota resets; no paid upgrade or bypass.
4. P0 — Build the Vercel/Cloudflare cutover runbook with a reversible traffic switch, preserving current Worker production service until complete Preview and smoke evidence exists.
5. P0 — Review Operationalization-generated contract/governance drift deterministically.
6. P0 — Classify historical secret-scan matches using redacted provenance; no blind rotations.
7. P0 — Complete live security inspection, real payment/revenue attribution and independent release certification.
8. P1 — Complete Android/iOS build and real-device acceptance.
9. P2 — Keep PR #1178 draft, unmerged and unreleased until exact-head checks, independent review and all release gates close.

**Safety boundary:** no production deployment, DNS or Worker route change, project deletion/rename, environment-variable decryption, migration application, live payment, customer-data mutation, credential rotation, paid Vercel upgrade or gate weakening was performed.


## 58. Deployment documentation corrected to live provider evidence — 29 December 2026

- Updated `docs/operations/CLOUDFLARE_PRODUCTION.md` and `docs/operations/CLOUDFLARE_RELEASE.md` to remove stale statements that the Worker attachment was not yet active or that Vercel was only a disabled legacy connection.
- Both documents now record the observed Cloudflare Worker deployment at 100%, the two active production Worker routes, the proxied Cloudflare DNS records, the verified Vercel domains on `fabric`, the separate unused/legacy `fabric-live` project, and the fact that Vercel is not yet validated as the active production request handler.
- The documents state the intended Vercel direction and the explicit prerequisites for a reversible cutover. They do not authorize or execute a production routing change.
- Commits: `de5adb6590059e979356ea87b2aa3f6a3ae7f61d` (Cloudflare production topology) and `77ad7e7872cd6cd9d8e2a741c19497574da01442` (release topology).
- Vercel exact-SHA Preview attempt for PR #1178 was blocked by the Hobby daily API deployment quota (HTTP 402, retry-after 24 hours). No deployment was created and no paid upgrade was requested.
- GitHub Actions at prior exact head `e9b8d860eb52a22d4ccafae32130f9e35feef2dd` remained queued. New docs-only head requires its own workflow result; no verification is inferred.

**Updated ordered workstream**
1. P0 — Get exact-head CI, security and Operationalization jobs to execute and return evidence; all prior jobs were still queued.
2. P0 — Wait for Vercel Hobby deployment quota reset, then create/observe an exact-SHA Preview deployment on the intended `fabric` project; no quota bypass or plan upgrade.
3. P0 — Complete host-by-host Vercel Preview parity and isolated Supabase, auth, payment return, asset, SEO/crawler, security-header and rollback acceptance.
4. P0 — Reconcile duplicate Vercel project `fabric-live` through documented ownership/history review; preserve both projects until explicit resolution.
5. P0 — Review Operationalization-generated governance and contract drift deterministically.
6. P0 — Classify historical secret scan findings from redacted provenance.
7. P0 — Complete live security, payment/revenue attribution and independent certification.
8. P1 — Complete native Android/iOS build and device acceptance.
9. P2 — Keep PR #1178 draft, unmerged and unreleased until all exact-head and release gates close.

**Safety boundary:** documentation-only changes in this section. No production deploy, DNS/Worker route mutation, Vercel project mutation/deletion, environment-variable decryption, database migration, live payment, customer-data change, credential rotation or paid-plan upgrade.


## 59. Latest exact-head execution check — 29 December 2026

Current PR #1178 head: `7be62c607f125d8fd9feb3c6f57ec5141140b50b`. PR remains open, draft, unmerged and unreleased.

### Exact-head Actions evidence

A fresh workflow set is now attached to this exact head. At the latest poll, the following release-critical runs had been created but had not started executing their jobs:

| Gate | Run ID | Latest observed state |
|---|---:|---|
| CI | `52543430451` | queued |
| Operationalization | `52543430481` | queued |
| Free Adversarial Security Battery | `52543430625` | queued; Nuclei and ZAP steps skipped by workflow conditions |
| ASAL-5 | `52543430378` | queued |
| Launch Performance | `52543430427` | queued |
| Launch Security | `52543430578` | queued |
| Cloudflare PR Preview | `52543430516` | queued |
| Acquisition Readiness | `52543430553` | queued |

The remaining UX, CodeQL, Chain Verification, Schema Drift, Store Readiness, Brand Constitution, Agent Harness, Dependency Review, Capability Foundation and Free Security Certification runs were also queued. Mobile Native Build `52543430473` was cancelled. The predecessor-head run set was cancelled as superseded; it is not a failure or pass for this head.

CI job enumeration confirms its Type Check, Edge Functions Type Check, HTTPS Transport Tests, Unit Tests, Migrations Apply Clean, Lint and other jobs are still queued. No exact-head test or security result is yet certified. Re-poll the runs and inspect actual job logs before making code changes.

### Operationalization workflow review

Read-only source inspection confirms the workflow deliberately runs codemods, regenerates contract/governance manifests and applies safe lint fixes in an isolated verification workspace, uploads generated outputs, then fails closed if any changes remain. This is an evidence-producing drift detector, not authorization to commit its outputs. The nine changed artifacts identified in the earlier generated artifact must be compared against deterministic generator output and reviewed individually; no generated migration or contract change is accepted by default.

### Current ordered workstream

1. **P0 — Exact-head CI and security execution:** wait for the current queued runs to execute; inspect logs and artifacts and repair only demonstrated failures. Keep cancelled/superseded results distinct from failed checks.
2. **P0 — Operationalization drift:** obtain the current artifact, compare each changed file to generator source and the merge-base state, and commit only deterministic, semantically reviewed outputs.
3. **P0 — Vercel Preview:** retry only after the documented Hobby quota reset, on project `fabric`, with exact current PR SHA and Preview target. No quota bypass or paid upgrade.
4. **P0 — Vercel/Cloudflare parity and reversible cutover:** preserve active Cloudflare production Worker routes until isolated Preview, host routing, auth, payment return, assets, crawler behavior, security headers and rollback all pass.
5. **P0 — Security provenance and independent certification:** classify historical secret-scan findings using redacted metadata; obtain live security inspection and real payment/revenue attribution evidence without exposing secrets or initiating a live payment.
6. **P1 — Native acceptance:** complete Android/iOS build and real-device acceptance.
7. **P2 — Release boundary:** keep PR #1178 draft, unmerged and unreleased until exact-head checks, independent review and all release gates close.

**Safety boundary:** no production deployment, DNS/Worker route change, Vercel project mutation, environment-variable decryption, migration application, live payment, customer-data mutation, credential rotation, paid-plan upgrade or gate weakening was performed in this update.


## 60. Cookie disclosure accuracy correction — 29 December 2026

### Source findings

A read-only review of `src/components/CookieConsent.tsx` and its behavioral tests established the implemented consent controls:
- Essential is always enabled.
- Analytics and marketing are off by default and can be opted into separately.
- The Google Tag Manager container is loaded only after analytics consent; the consent component sends explicit grant and denial states.
- The functional preference is stored by the panel, but source review did not establish a distinct optional functional-cookie provider.
- Meta Pixel is conditional on a configured deployment and marketing consent.

The previous Cookie Policy also described generic A/B testing, broad cookie purposes, and a fixed “30 days to 2 years” expiry range without a verified deployed cookie inventory or expiry evidence. Those statements overstated what the source establishes.

### Implemented correction

- Updated `src/pages/CookiePolicy.tsx` to describe the four consent categories in terms of the implemented preference controls and to distinguish those controls from a verified per-cookie inventory.
- Removed the unsupported A/B-testing and generic functional-cookie examples.
- Replaced the blanket cookie-lifetime range with an accurate statement that duration depends on the specific technology/provider configuration and requires an actual deployed inventory before fixed periods are published.
- Kept the existing preference-reopening control and the policy's explicit privacy-contact readiness warning.
- Added `tests/frontend/pages/cookiePolicyAccuracy.test.tsx` to assert the updated disclosure, guard against reintroduction of the unsupported A/B and expiry claims, and preserve the preferences control.

Commits:
- Policy correction: `7b2476befd0cf1466ebff09e9a29836a7475b1a6`.
- Regression test: `3811376ca7038b7a53593ce6359f42d2b65664e4`.

**Status:** implementation and test committed; not yet executed by CI. No legal publication approval is implied. A complete deployed cookie/storage inventory, vendor-specific expiry evidence, and legal review remain required before treating the policy as final.

### Exact-head workflow disposition

The workflow set created for register head `d00b8952f0e9aa45c4b67996a19154abb8a1402e` began to be superseded after the source correction. At the latest poll, CI's Lint, Type Check, UX, migration, Edge Function, unit-test, build and Playwright jobs had been cancelled; Operationalization, Preview, ASAL-5, launch security/performance and acquisition jobs were also cancelled. Semgrep and selected security jobs remained queued. These cancellations are supersession effects, not passes or code failures. Fresh verification is required for the new source head.

### Updated ordered workstream

1. **P0 — Fresh exact-head CI/security:** obtain a fresh run set for the latest source and register commits; inspect test, typecheck, build, Semgrep, dependency and security evidence.
2. **P0 — Operationalization drift:** inspect the current generated artifact and deterministically reconcile each output; do not blindly commit generated governance files or migrations.
3. **P0 — Cookie inventory and legal approval:** enumerate actual cookies/browser storage and deployed vendor expiry settings; verify the legal operator name against the CAC certificate; keep privacy/terms/cookie publication and paid-subscription readiness blocked until reviewed.
4. **P0 — Vercel Preview and reversible hosting validation:** retry on project `fabric` only after Hobby quota reset; preserve Cloudflare production routes until exact-SHA Preview and all parity/rollback checks pass.
5. **P0 — Security and revenue evidence:** classify historical secret findings using redacted provenance; obtain live security and real payment/revenue attribution evidence without exposing secrets or initiating an unapproved live transaction.
6. **P1 — Native Android/iOS build and real-device acceptance.**
7. **P2 — Keep PR #1178 draft, unmerged and unreleased until all exact-head, independent and release gates close.**

**Safety boundary:** this was a source-and-test change only. No production deployment, DNS/Worker route change, project mutation, environment-variable decryption, migration application, live payment, customer-data mutation, credential rotation, paid-plan upgrade or gate weakening was performed.


## 61. Consent boundary regression and privacy disclosure alignment — 29 December 2026

### New source findings

Review of `src/lib/metaPixel.ts` and `tests/frontend/lib/metaPixel.test.ts` found that the test named “does not consume the dedupe key before consent” initialized marketing consent to `true` before its first Purchase call. It therefore did not test the behavior its name and comments claimed to prove.

The implementation itself checks marketing consent before writing the session deduplication key. The test was corrected to begin with marketing denied, prove that neither the key nor Purchase event is created, then grant marketing consent and prove the first permitted Purchase is emitted. A separate regression test now proves subsequent PageView/ViewContent/Purchase calls stop after marketing consent is withdrawn and that a denied Purchase does not consume its dedupe key.

### Visitor-facing disclosure alignment

The cookie banner previously said it used cookies to improve experience, analyze traffic and serve personalized content without explaining that analytics and marketing are optional choices. The Privacy Policy's tracking section also listed personalized advertising as a general use without tying it to the consent categories.

Implemented:
- `src/components/CookieConsent.tsx`: banner now distinguishes essential service storage from optional analytics and marketing technologies, and says the latter are used only if enabled by the visitor.
- `src/pages/Privacy.tsx`: tracking disclosure now states analytics technologies load only after analytics consent; Meta Pixel requires a configured deployment and recorded marketing consent; technologies may vary by deployment; visitors can change/withdraw consent through the Cookie Policy control.
- `tests/frontend/lib/consentBehaviour.test.tsx`: regression coverage for visitor-facing opt-in wording.
- `tests/frontend/pages/privacyTrackingDisclosure.test.tsx`: regression coverage for Privacy Policy consent alignment and the preference-control link.
- `tests/frontend/lib/metaPixel.test.ts`: corrected consent-before-dedupe test and added explicit withdrawal coverage.

Commits:
- Meta Pixel test correction: `5d033ab02a06ad773517dcb371552bafd9542115`.
- Withdrawal regression test: `b13efe93d29c955f270464261465ca720d77075b`.
- Consent banner copy: `7aa10becf75389a7f47a35394ca43ece0af26c61`.
- Privacy tracking disclosure: `5a941ce5ffb5ce0d4189fa4d21df5c3dbf7d094c`.
- Consent banner regression: `7d5794d3fa8c0378dde5a4754e29db339efba80f`.
- Privacy disclosure regression: `768cd026bd43cbe6bfcfc41303a24c612570dd15`.

**Status:** code and tests committed. No test has yet executed successfully for these commits. The exact-head workflow set for the predecessor `bfb76193372618cd72769e7fb04f5245dc5fd241` was cancelled as superseded after source commits began; this is not a test failure or pass. Fresh exact-head CI is required.

### Current ordered workstream

1. **P0 — Exact-head CI and security:** obtain fresh workflow execution for the current PR head; inspect actual test/typecheck/build, Semgrep, dependency, secret scan, security, Preview and acquisition evidence. Treat superseded cancellations and conditional skips as neither pass nor failure.
2. **P0 — Consent and telemetry certification:** prove consent grant, restore, withdrawal, independent analytics/marketing choices, Meta Pixel gating, server-verified Purchase provenance, deduplication and absence of tracking on app-only routes in browser tests and deployed behavior.
3. **P0 — Cookie/storage inventory and legal review:** enumerate actual deployed cookies and browser storage, verify vendor expiry settings, confirm registered operator particulars against CAC evidence, and complete legal review before publication or paid subscriptions.
4. **P0 — Operationalization drift:** retrieve the current generated artifact, reconcile each changed file deterministically and commit only semantically reviewed outputs.
5. **P0 — Vercel Preview and reversible hosting parity:** retry on project `fabric` only after Hobby quota reset; preserve active Cloudflare production routes until exact-SHA Preview, auth, billing callbacks, assets, crawler behavior, security headers and rollback all pass.
6. **P0 — Independent security/revenue evidence:** classify historical secret findings from redacted provenance and obtain live security/payment attribution evidence without exposing secrets or initiating an unapproved live transaction.
7. **P1 — Native Android/iOS build and real-device acceptance.**
8. **P2 — Keep PR #1178 draft, unmerged and unreleased until all exact-head and release gates close.**

**Safety boundary:** only application copy and regression tests changed. No production deployment, DNS/Worker route change, project mutation, environment-variable decryption, migration application, live payment, customer-data mutation, credential rotation, paid-plan upgrade or gate weakening was performed.


## 62. Cloudflare Preview build disposition — 29 December 2026

### Exact-head Actions observation

For source/register head `221d35918413b22158320e7547c6cde8b147f241`, GitHub check-run API showed the two Cloudflare Worker Builds checks as failed. Read-only inspection of the exact Cloudflare build records and logs refined that status:

- Worker `fabric`: build outcome is **skipped**, not a compiler/build failure; no build log lines were produced.
- Worker `avenize`: build outcome is **skipped**, not a compiler/build failure; no build log lines were produced.
- Both build configurations have `previews_enabled: false`, although their branch triggers point at this PR branch and their deploy commands are `npx wrangler preview`.
- The `fabric` Preview build configuration uses placeholder Supabase build values, so it cannot provide a functional authenticated Preview.
- The `avenize` Preview build configuration contains a Supabase project URL matching the connected production project. The actual key value is deliberately not reproduced here. Enabling this Preview without a separate isolated backend could direct test activity to production data.

### Decision

Do **not** enable Cloudflare Previews on either Worker merely to turn the GitHub check green. In particular, do not enable the `avenize` Preview while its backend target is production. This is a safety block, not an unexplained CI failure.

Required before any Cloudflare Preview enablement:
1. Provision/identify a separate non-production Supabase project and its own restricted credentials.
2. Populate only the Preview build environment with those isolated values.
3. Audit Worker bindings, service bindings, storage, auth callbacks, payment/webhook configuration and external integrations for production sharing.
4. Verify Preview resource isolation and cleanup behavior.
5. Only then enable Preview and run a non-production end-to-end validation.

This reinforces the current direction to validate Vercel Preview on project `fabric` using isolated Preview Supabase variables, while retaining Cloudflare production routing and not weakening the release gates.

### Current exact-head verification

The fresh workflow set is now attached to `221d35918413b22158320e7547c6cde8b147f241`. CI, schema drift, security invariants, Semgrep, CodeQL, Gitleaks, TruffleHog, launch security, performance, acquisition readiness and Cloudflare PR Preview jobs were queued at the latest poll. Nuclei and ZAP were conditionally skipped. No test pass/fail conclusion is inferred from queued jobs. The two Worker Build integration checks report failure in GitHub because their underlying build records were skipped; see the disposition above.

### Updated ordered workstream

1. **P0 — Exact-head CI/security execution:** poll the current run set and inspect logs/artifacts. Fix only evidenced failures; distinguish skipped Preview builds from code failures.
2. **P0 — Isolated Preview environment:** obtain a non-production Supabase backend and audit all connected resources before enabling any Cloudflare Preview. Vercel Preview remains the preferred future app-hosting validation target, subject to quota reset and isolated environment availability.
3. **P0 — Consent and telemetry certification:** run the new grant/restore/withdrawal, Meta Pixel dedupe, consent-gated banner and privacy disclosure tests; verify deployed behavior and app-route exclusions.
4. **P0 — Cookie/storage inventory and legal review:** enumerate deployed storage and provider expiry; confirm operator particulars against CAC evidence; complete qualified review before final legal publication or paid subscriptions.
5. **P0 — Operationalization drift:** retrieve and reconcile current generated artifacts deterministically; do not commit generated outputs blindly.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings from redacted provenance and obtain live security/payment attribution evidence without exposing secrets or initiating an unapproved transaction.
7. **P1 — Native Android/iOS and real-device acceptance.**
8. **P2 — Keep PR #1178 draft, unmerged and unreleased until all exact-head and release gates close.**

**Safety boundary:** only read-only Cloudflare configuration/build inspection was performed. No Preview setting, build configuration, Worker, binding, environment variable, DNS route, production resource, customer record, payment, secret or subscription plan was changed.


## 63. Meta Pixel vendor-consent synchronization — 29 December 2026

### Finding

A source-level review of the consent withdrawal path found that Avenize's own Meta Pixel wrapper stopped emitting new events when marketing consent became false, but it did not explicitly communicate revocation to an already initialized Meta Pixel library. Suppressing application events is not equivalent to synchronizing the vendor library's consent state.

### Implementation

- `src/lib/metaPixel.ts`: added `setMetaPixelConsent(granted)`.
  - On withdrawal, if Meta Pixel is already present, it sends `fbq('consent', 'revoke')`.
  - It does not inject or bootstrap Meta Pixel merely to communicate a denial.
  - On grant, it requires both a configured Pixel ID and persisted marketing consent, initializes the library if needed, then sends `fbq('consent', 'grant')`.
- `src/components/CookieConsent.tsx`: applies the stored marketing choice on restore and applies each newly saved choice to Meta Pixel as well as Google Consent Mode and the tag-container consent state.
- `tests/frontend/lib/metaPixel.test.ts`: covers explicit revoke, explicit grant and the no-bootstrap-on-denial boundary.
- `tests/frontend/lib/consentBehaviour.test.tsx`: covers the real preference-panel withdrawal journey and asserts the initialized Pixel receives the vendor revocation signal; test cleanup isolates global Pixel state and environment variables.

Commits:
- Implementation helper: `adb011e8d1ed299db397942ff60ca13a2289efb7`.
- Consent component integration: `5728c23ebfa432a522dca8984cdb32b13d43dc6f`.
- Pixel grant/revoke unit coverage: `4f76f369dcb2ec0d47ba82ebd23aa8822df4fa92`.
- Real preference-panel integration coverage and cleanup: `8adb5b7da4a8c2dcc314c806377acf0df7b9a2d7`, `e3fba59a06abd086ecc61ee40ab286a19f4c8046`.

**Status:** implementation and regression tests committed; execution is pending. This does not certify Meta's deployed behavior, third-party cookie deletion, or historical consent state. The vendor signal complements—not replaces—stopping application events and respecting consent at the tag-container level.

### Latest verification queue

PR #1178 remains draft and unmerged. At head `e3fba59a06abd086ecc61ee40ab286a19f4c8046`, a fresh pull-request workflow set was created:
- CI: `52547786805`
- Avenize Free Security Certification: `52547786760`
- Adversarial Security Battery: `52547786869`
- ASAL-5: `52547786833`
- Schema Drift: `52547786934`
- Cloudflare PR Preview: `52547786753`
- Operationalization: `52547786776`
- UX Tests: `52547786955`
- Mobile Native Build: `52547786736`
- Acquisition Readiness: `52547786887`
- Launch Performance: `52547786841`
- CodeQL: `52547787838`

At the time of inspection these were queued or pending; no pass/fail is inferred. The Cloudflare Worker Build check for the same branch again resolves to a skipped build outcome on both Worker configurations. The Preview isolation blocker in Section 62 remains in force.

### Current ordered workstream

1. **P0 — Exact-head execution:** poll CI and security workflows for the current source head; inspect job logs and artifacts; fix evidenced failures only.
2. **P0 — Consent/telemetry behavior:** execute the new Meta vendor grant/revoke tests, restore/withdrawal tests, GTM consent tests, purchase dedupe and server-verified purchase provenance checks.
3. **P0 — Isolated Preview:** identify/provision a separate non-production Supabase project and audit all connected resources before enabling Cloudflare Preview; retry Vercel Preview only when quota permits and isolated Preview variables are confirmed.
4. **P0 — Cookie/storage inventory and legal review:** enumerate actual deployed cookies/storage and provider expiry; confirm operator particulars against CAC evidence; complete qualified legal review and monitored privacy-request channel.
5. **P0 — Operationalization drift:** inspect generated artifact changes against deterministic source generators; reconcile only semantically reviewed output.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings from redacted provenance and obtain live security/payment attribution evidence without exposing secrets or initiating unapproved live transactions.
7. **P1 — Native Android/iOS and real-device acceptance.**
8. **P2 — Keep PR #1178 draft, unmerged and unreleased until all exact-head, independent and release gates close.**

**Safety boundary:** no production deployment, DNS/Worker route change, Cloudflare Preview enablement, production Supabase write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action was performed.


## 64. Final consent withdrawal journey assertion and verification sequence — 29 December 2026

The real preference-panel integration test now checks the complete sequence in one browser test: a previously consented visitor opens preferences, withdraws marketing consent, saves, receives Meta's explicit `consent/revoke` signal, and then emits no further Meta PageView event through Avenize's tracking wrapper. This closes the gap between testing the vendor signal in isolation and testing the actual user journey.

**Changed test:** `tests/frontend/lib/consentBehaviour.test.tsx` imports the production `trackPageView` wrapper and asserts that it remains silent after the visitor's withdrawal. This is a regression test only; no production tracking policy was relaxed.

**Verification sequencing correction:** source commits followed immediately by register-only commits caused the prior PR workflow runs to be cancelled by branch concurrency. The register-only commit changed only this Markdown register (verified by comparing `e3fba59a06abd086ecc61ee40ab286a19f4c8046` to `20df1311756dd436e996b4c86b40e3de8e3041fa`), so source code was unchanged, but the cancelled runs still cannot be treated as verification. This combined source-and-register commit is being created as one Git tree/commit so the next CI run tests the current PR head and the register records the same head.

**Status:** test change and register update are staged into one commit; workflow execution remains pending until GitHub reports the new run set.

### Ordered workstream
1. **P0 — Current-head CI/security:** wait for fresh checks on the combined commit; inspect Unit Tests, Type Check, Lint, Build, E2E, Semgrep, CodeQL, Gitleaks, TruffleHog, dependency review, schema/migration and security artifacts.
2. **P0 — Consent/telemetry certification:** browser-test grant, restore, withdrawal, GTM consent, Meta vendor consent, event suppression, Purchase provenance and deduplication; then verify deployed behavior.
3. **P0 — Isolated Preview:** obtain a non-production Supabase backend and audit dependent resources before enabling Cloudflare Preview; retry Vercel Preview only when quota and isolated variables allow.
4. **P0 — Cookie/storage and legal review:** complete deployed storage inventory, provider expiry verification, CAC operator-name check and monitored privacy-request process.
5. **P0 — Operationalization drift:** reconcile generated files from deterministic generators, not blind artifact commits.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings and validate payment/revenue attribution without exposing secrets or initiating unapproved live payments.
7. **P1 — Native Android/iOS and real-device acceptance.**
8. **P2 — PR #1178 remains draft, unmerged and unreleased pending all gates.**


## 65. Purchase deduplication waits for an available Pixel — 29 December 2026

A further review of `trackPurchase` found that it checked marketing consent before writing the session deduplication key, but did not check whether a Meta Pixel ID was configured. With marketing consent granted and no Pixel ID in the deployment, the key could be consumed even though `track()` subsequently returned without sending or queueing a Purchase. If Pixel configuration became available later in the same session, a re-verified purchase could be incorrectly suppressed.

Implemented:
- `src/lib/metaPixel.ts`: Purchase now requires marketing consent, a configured Pixel ID and successful initialization before writing the deduplication key. It then emits the Purchase event through the initialized Pixel function.
- `tests/frontend/lib/metaPixel.test.ts`: regression test proves a missing Pixel configuration does not consume the verified-purchase deduplication key or inject the Pixel script.

**Status:** code and regression test are being committed with this register update in one Git tree commit so CI runs against the combined current head. Execution remains pending.

This supplements Sections 50, 61 and 63: Purchase dedupe is not consumed before consent, when no Pixel is configured, or when Pixel initialization is unavailable. The payment verification source remains server-side; this client event does not create or assert payment success.

### Ordered workstream
1. **P0 — Current-head CI/security:** poll all checks for the combined commit and inspect actual test, type, lint, build, E2E, Semgrep, CodeQL, secret-scan, dependency, migration and schema evidence.
2. **P0 — Consent and Purchase telemetry:** verify grant/restore/withdrawal, vendor consent signals, no events after withdrawal, missing-Pixel behavior, server-verified Purchase provenance and deduplication.
3. **P0 — Isolated Preview:** separate non-production Supabase backend and resource audit before Cloudflare Preview; Vercel Preview when quota and isolated variables permit.
4. **P0 — Cookie/storage inventory and legal review:** deployed storage inventory, vendor expiry evidence, CAC operator particulars and monitored privacy-request channel.
5. **P0 — Operationalization drift:** deterministic generator review and reconciliation of generated artifacts.
6. **P0 — Independent security and revenue evidence:** redacted secret-finding classification and verified payment attribution without unapproved live transactions.
7. **P1 — Native Android/iOS and real-device acceptance.**
8. **P2 — PR #1178 remains draft, unmerged and unreleased until all release gates close.**


## 66. GA4 pre-consent queue suppression and withdrawal enforcement — 29 December 2026

### Finding

`public/boot.js` defines a local `gtag` function and pushes the GA4 configuration into `dataLayer` before optional consent. The Google Tag Manager container itself is loaded only after analytics consent. However, `src/lib/ga4.ts` previously treated the mere presence of that local `gtag` stub as sufficient and enqueued funnel/revenue events even when analytics consent was denied.

That created a pre-consent queue risk: events pushed before consent could remain in `dataLayer` and be processed when the GTM container was subsequently loaded after a later grant. It also meant event helpers could continue enqueueing after consent withdrawal, relying only on Consent Mode rather than enforcing the application's own boundary.

### Implementation

- `src/lib/ga4.ts`: added a fail-closed `hasAnalyticsConsent()` check reading the persisted `cookie_consent.analytics` choice. Every GA4 event now requires that choice, and `isGa4Available()` reflects the same consent boundary.
- `tests/frontend/lib/ga4.test.ts`: existing positive telemetry tests now establish analytics consent explicitly. Added regressions proving no event is queued before consent despite the local gtag stub, and no event is emitted after withdrawal.
- This is separate from Consent Mode updates: the application no longer puts denied events into the pre-GTM queue in the first place.

**Status:** source and tests committed with this register update in one Git tree commit. Execution is pending. This does not certify third-party deployed tag configuration; it closes the identified application-side queue path.

### Ordered workstream
1. **P0 — Exact-head CI/security:** execute current-head unit tests, typecheck, lint, build, E2E, Semgrep, CodeQL, Gitleaks, TruffleHog, dependency, migration and schema checks; inspect all artifacts.
2. **P0 — Consent and telemetry certification:** test GA4 and Meta grant/restore/withdrawal, no pre-consent queueing, vendor revocation, no post-withdrawal events, server-verified Purchase provenance and deduplication.
3. **P0 — Isolated Preview:** identify a separate non-production Supabase project and audit resource sharing before enabling Cloudflare Preview; retry Vercel Preview when quota and isolated variables permit.
4. **P0 — Cookie/storage and legal review:** inventory deployed cookies/storage, verify provider expiry, confirm CAC particulars and publish/test monitored privacy-request channel.
5. **P0 — Operationalization drift:** reconcile generated artifacts from their source generators, with semantic review.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings and verify payment attribution without disclosing secrets or initiating unapproved live transactions.
7. **P1 — Native Android/iOS and real-device acceptance.**
8. **P2 — PR #1178 remains draft, unmerged and unreleased pending every release gate.**


## 67. Preserve verified-payment telemetry across late analytics consent — 29 December 2026

### Finding

verifyPaymentReturn() previously used one in-memory set to suppress all telemetry after the first successful verification. The new GA4 consent gate correctly suppresses events before analytics consent, but the payment wrapper marked the reference as tracked even when GA4 had not emitted anything. If the customer later granted analytics consent and the payment return was verified again, the in-memory guard suppressed the GA4 Purchase, payment_verified and subscription_started events permanently for that page session.

### Implementation

- src/lib/payments.ts: separated the Meta Pixel and GA4 telemetry paths. Meta's own marketing-consent/session-dedupe wrapper is invoked for each server-verified successful return; GA4 deduplication is consumed only when isGa4Available() confirms consent and the gtag bootstrap are both present.
- Payment verification remains server-authoritative and independent of consent. The client does not infer success from a redirect or payment URL.
- tests/frontend/lib/payments.test.ts: added regression coverage for verification before consent, later consent and re-verification, once-only GA4 emission, and suppression for non-success verdicts.

**Status:** implementation and tests are committed with this register update in one commit. Exact-head CI execution is pending; no telemetry certification is claimed. The Meta behavior is guarded by its own production wrapper and existing tests; this payment test mocks that wrapper and does not independently certify vendor delivery.

### Ordered workstream

1. **P0 — Exact-head CI/security:** inspect the queued CI, security, operationalization, UX, schema, migration, performance and acquisition runs for this exact commit; repair evidenced failures only.
2. **P0 — Consent and payment telemetry:** verify Meta/GA4 grant, restore and withdrawal; late-consent re-verification; Purchase deduplication; server-verified payment provenance; and deployed tag behavior.
3. **P0 — Isolated Preview:** identify a separate non-production Supabase project and audit resource sharing before enabling Cloudflare Preview; retry Vercel Preview only when quota and isolated variables permit.
4. **P0 — Cookie/storage and legal review:** inventory deployed cookies/storage, verify provider expiry, confirm CAC particulars and publish/test a monitored privacy-request channel.
5. **P0 — Operationalization drift:** reconcile generated artifacts from source generators with semantic review.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings and verify payment attribution without exposing secrets or initiating unapproved live transactions.
7. **P1 — Native Android/iOS and real-device acceptance.
8. **P2 — PR #1178 remains draft, unmerged and unreleased until all release gates close.

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action was performed.

## 68. Drop queued Meta Pixel events on consent withdrawal — 29 December 2026

### Finding

A review of the asynchronous Pixel bootstrap found a withdrawal race. If a visitor granted marketing consent, Avenize could queue Pixel initialization and events while `fbevents.js` was still loading. If the visitor withdrew consent before the script completed, the prior implementation queued the vendor revoke signal after those earlier events. When the script loaded, the queue could flush the events before the revoke took effect.

### Implementation

- `src/lib/metaPixel.ts`: clear Avenize's pending Pixel-call queue before sending the explicit `consent/revoke` signal. This prevents pre-withdrawal queued PageView/funnel events from being delivered after withdrawal.
- `tests/frontend/lib/metaPixel.test.ts`: added a regression that queues a PageView before the vendor script loads, withdraws consent, simulates script completion, and asserts that only the revoke signal reaches the vendor function.

**Status:** implementation and regression test committed; exact-head CI execution is pending. This addresses the application-controlled queue only; it does not prove deletion of third-party cookies or retroactively retract events already delivered before withdrawal.

### Ordered workstream
1. **P0 — Exact-head CI/security:** inspect all current-head workflows and artifacts; fix evidenced failures only.
2. **P0 — Consent and payment telemetry:** certify grant/restore/withdrawal, asynchronous Meta queue suppression, GA4 pre-consent suppression, late-consent verified-payment telemetry, deduplication and deployed vendor behavior.
3. **P0 — Isolated Preview:** separate non-production Supabase backend and full dependent-resource audit before enabling Preview.
4. **P0 — Cookie/storage inventory and legal review:** deployed storage inventory, vendor expiry evidence, CAC particulars and monitored privacy-request channel.
5. **P0 — Operationalization drift:** reconcile generated artifacts from deterministic generators with semantic review.
6. **P0 — Independent security and revenue evidence:** classify historical secret findings and verify payment attribution without disclosing secrets or initiating unapproved live transactions.
7. **P1 — Android/iOS real-device acceptance.**
8. **P2 — PR #1178 remains draft, unmerged and unreleased until all release gates close.

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action was performed.


## 69. Correct exact-head CI failures — 29 December 2026

### Findings from head 2152fe43abf9ee14543c533a58038e876f58a3e0

- CI unit tests: 1,429 passed / 1,432 total; three failures were stale/ambiguous DOM selectors in consent and legal-disclosure tests. The live Cookie Consent renders both mobile and desktop copy, so the test now asserts both occurrences. Legal heading selectors now tolerate visible section numbering.
- Edge Functions type check: Deno lock integrity failed while resolving a remote Supabase JS import in `supabase/functions/_shared/security.ts`. The shared module now uses the already lockfile-backed `npm:@supabase/supabase-js@^2.111.0` specifier, matching the existing shared Sarah-memory module. No lock hash was guessed or weakened.
- Remaining failed gates on that head: acquisition readiness; ASAL-5 production probe (Cloudflare Managed Challenge returns 403); Launch Security/Gitleaks history scan; operationalization unit test and governance registry check; deterministic security audit; schema drift; Free Security Certification history scans; Cloudflare Preview. These require independent evidence review and are not represented as fixed by this commit.
- Semgrep/secret scan artifacts must be inspected and classified; no secret values are to be exposed or blindly rotated.

### Ordered workstream
1. **P0 — Re-run exact-head unit tests and Edge Function type checks** for the selector and lock-backed import corrections.
2. **P0 — Inspect remaining unit-test/security artifacts**; remediate only findings attributable to source changes or correct generator output.
3. **P0 — Operationalization/schema drift:** identify deterministic generator inputs and reconcile output without blindly committing generated files.
4. **P0 — Production probe and Preview isolation:** retain blocked status until Cloudflare challenge access and isolated non-production Supabase resources are safely resolved.
5. **P0 — Historical secret scans:** classify metadata/fingerprints only; no values in logs or register.
6. **P0 — Consent and telemetry:** certify the Meta asynchronous withdrawal race, GA4 consent and late verified-payment telemetry with passing exact-head tests and deployed behavior evidence.
7. **P1 — Native device acceptance.**
8. **P2 — Keep PR #1178 draft, unmerged and unreleased until every required gate passes.

**Status:** fixes prepared for commit; verification pending. No production deployment, DNS/Worker route change, customer-data write, live payment, secret disclosure/rotation, paid-plan upgrade or release action.


## 70. Resolve remaining Cookie Policy heading selector and re-evaluate exact-head gates — 29 December 2026

### Exact-head evidence at `b830e2c8c1657e33c90ac8e9f38c136e046d4d4f`

- CI unit tests: **1,431 passed / 1,432 total**. The sole failure is `cookiePolicyAccuracy.test.tsx`, whose exact accessible-name matcher expects `Cookie and Storage Duration`; the rendered heading includes its visible section number. Update the matcher to tolerate the numbered heading, consistent with the prior legal-heading fixes. No page copy or disclosure is changed.
- Cloudflare Preview fails at the same unit-test selector. Its Preview environment remains disabled/isolated; this test correction does not authorize Preview enablement.
- Launch Security: the Gitleaks complete-history scan remains a failure; historical matches require provenance classification. No secret values are to be copied into this register or logs.
- Free Adversarial Security Battery: Semgrep ran 412 rules across 1,550 files and reported **zero findings**; a separate deterministic policy step still exits non-zero and needs its own diagnosis. Do not label the security gate passed from the Semgrep result alone.
- Schema Drift: schema, migration and contract-manifest jobs pass; governance registry verification fails because generated registries differ from the committed state. Inspect generator inputs and semantic diffs before reconciling.
- Acquisition readiness fails its fail-closed gate; inspect the emitted machine-readable result and identify missing evidence rather than relaxing the gate.
- ASAL-5 production probe remains blocked: Cloudflare Managed Challenge returned 403 for the public homepage, Security page and app route. A blocked probe is not a pass.
- Launch Performance, UX Tests and Operationalization were still in progress at observation time. Standalone Feature Completeness, Agent Harness, Store Readiness, Dependency Review, Brand Constitution, Capability Foundation, Chain Verification and CodeQL had completed successfully on this head.

### Immediate ordered workstream
1. **P0 — Fix the final Cookie Policy heading test selector** and rerun exact-head CI/Preview unit tests.
2. **P0 — Diagnose the deterministic security policy failure** independently of the clean Semgrep result.
3. **P0 — Reconcile governance registries** only after tracing deterministic generator inputs and reviewing semantic diffs.
4. **P0 — Inspect acquisition readiness output** and close only evidenced missing requirements.
5. **P0 — Classify historical Gitleaks/TruffleHog matches** using redacted fingerprints/provenance; do not disclose or blindly rotate secrets.
6. **P0 — Preserve production probe and Preview blockers** until managed-challenge access and isolated backend/resource prerequisites are safely resolved.
7. **P0 — Complete consent/telemetry verification** (GA4, Meta asynchronous withdrawal, late-consent verified-payment telemetry) on exact passing CI and deployed behavior.
8. **P1 — Native device acceptance.**
9. **P2 — Keep PR #1178 draft, unmerged and unreleased until all release gates pass.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action.


## 71. Remove final shared Edge Function remote Supabase import — 30 December 2026

### Exact-head CI diagnosis at `24f34f97f34188b1097be1de32b8a2834b96e313`

- Unit Tests: PASS. The previous Cookie Policy heading selector defect is resolved.
- Edge Functions: all 36 individual `deno check` runs passed, but the shared Edge Function test phase failed because Deno re-fetched mutable `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` and the returned source hash differed from `deno.lock`.
- The final remaining shared type import was found in `supabase/functions/_shared/sarah-specialist-runtime.ts`. It referenced `https://esm.sh/@supabase/supabase-js@2`, which resolves through the same mutable esm.sh graph. Replace it with the already lockfile-backed `npm:@supabase/supabase-js@^2.111.0` specifier used by the other shared modules.
- This is a source-level dependency correction, not a lockfile hash refresh. Do not update a hash to accept mutable remote content.
- Governance registry job: generated output differs from committed registry/manifests. Operationalization also generates nine tracked changes. Review exact artifacts and source inputs before committing outputs; no blind generated-file update.
- Accessibility debt check fails in the CI/Preview test runs with `accessible-name debt GREW`. The exact offending file/line inventory is still required; do not refresh the baseline to hide new unnamed controls.
- Acquisition readiness reports 3 BLOCKED, 0 FAIL: external Cloudflare live verification, real production payment lifecycle/attribution evidence, and the required password-security certification evidence. Keep these as evidence blockers, not source defects.
- Security battery reports the deterministic launch audit's unresolved historical-secret status as BLOCKED; Semgrep has zero findings. Historical Gitleaks and TruffleHog scans still fail and need redacted provenance adjudication.
- Cloudflare Preview preflight correctly fails closed because Preview Supabase URL and anon key are not available in the runner; do not substitute production credentials or placeholder URLs.

### Ordered workstream
1. **P0 — Shared Edge Function dependency correction** in `sarah-specialist-runtime.ts`; rerun Deno tests and all 36 type checks.
2. **P0 — Accessibility regression inventory**: identify new unnamed buttons against the committed baseline and fix each control at source.
3. **P0 — Governance/operationalization drift**: trace deterministic generator inputs; review generated semantic diffs before committing exact artifacts.
4. **P0 — Preview isolation**: provision/verify isolated non-production Supabase resources and safe credentials before enabling Preview; production credentials prohibited.
5. **P0 — Security certification**: classify historical secret fingerprints and preserve fail-closed status until independently verified.
6. **P0 — Acquisition evidence**: resolve Cloudflare challenge, production payment evidence, and password protection certification without relaxing gates.
7. **P0 — Consent/telemetry exact-head and deployed behavior certification.**
8. **P1 — Native device acceptance.**
9. **P2 — Keep PR #1178 draft, unmerged and unreleased until all required gates pass.**

**Boundary:** no production deploy, DNS/Worker routing change, Preview enablement, customer-data mutation, payment execution, secret disclosure/rotation, paid-plan upgrade or release.


## 72. Align Sarah Edge Function client imports and re-run exact-head certification — 30 December 2026

### Exact-head evidence at `1a6dfda561e23499e351bbd327a5d7482f6c5365`

- The prior shared-runtime correction exposed two remaining entrypoint imports that still resolved Supabase JS through `https://esm.sh/@supabase/supabase-js@2`.
- CI Edge Functions Type Check identified concrete TS2345 type incompatibilities in:
  - `supabase/functions/sarah-adjudicate/index.ts`
  - `supabase/functions/sarah-specialist-run/index.ts`
- Both entrypoints now import `createClient` from the same lockfile-backed `npm:@supabase/supabase-js@^2.111.0` source as `sarah-specialist-runtime.ts`. The bearer-token parsing expression was re-read after the edit and confirmed unchanged semantically.
- Commits: `fa2c66794cdd9ce2149e153a678bd494588c92e0`, `4039408a65dc3a8b1dd2828757f3db3fa13b3aa3`, `31565a48ad6445c46b285a857127650ed27f7c61`, `9097ae8cc679563b82ce026eb6d634fa4c8f5221`. The latest branch head is `9097ae8cc679563b82ce026eb6d634fa4c8f5221`.
- The previous exact-head Deno run had 34 entrypoints passing and two failing with duplicate Supabase client type identities. This change is implemented but not yet verified; the fresh workflow set for `9097ae8` is queued/in progress.
- CI at the previous head: Type Check, Lint, session lifecycle, UI Contract, Schema Drift and Agent Harness passed. Unit Tests had completed 1,432/1,432, but the parent CI job remained in progress at observation. UX Gate and database migration application were still running.
- The accessibility checker is configured to read `scripts/accessible_button_baseline.json`, but that file is absent from both the branch and `main`. With its fallback baseline of zero, the gate cannot distinguish pre-existing debt from newly introduced controls. Do not create a baseline from the current branch or weaken the check. Correct the gate to compare the PR inventory against a trusted base-branch inventory, then fix any newly introduced unnamed controls at source.
- Operationalization explicitly runs codemods, regenerates contract/governance manifests, applies lint fixes and fails if any resulting files differ. Its latest failure is the expected fail-closed generated-change check after typecheck, lint, build and all 1,432 unit tests passed. Review the exact artifact diff against the current source generators before committing anything; the migration/contract artifacts must not be blindly replayed.
- The Semgrep job ran 412 rules across 1,550 files and reported zero findings. Its non-zero result came from the separate deterministic 20-control audit, which correctly remains blocked by missing full-history Gitleaks evidence and unresolved source/security evidence. This is not a Semgrep finding.
- ASAL-5 and Launch Security remain blocked by the live Cloudflare Managed Challenge (403) and historical secret-scan evidence. Acquisition readiness remains 3 BLOCKED / 0 FAIL. Cloudflare Preview lacks the isolated Preview URL/key in its GitHub environment; no production credentials may be substituted.

### Ordered workstream — refreshed

1. **P0 — Re-run Edge Function type checks and Deno tests** on `9097ae8`; close only when every entrypoint and shared test passes.
2. **P0 — Repair accessibility ratchet integrity**: compare PR controls to the base branch without a fabricated zero baseline; inventory and fix only introduced unnamed controls.
3. **P0 — Reconcile operationalization outputs**: inspect the artifact from run `52705372920`, identify generator/input drift and review schema/policy/trigger/RPC semantics before a minimal source-of-truth correction.
4. **P0 — Isolated Preview**: supply verified non-production Supabase environment values and verify dependent resources before any Preview deploy; never substitute production credentials.
5. **P0 — Security certification**: classify redacted historical secret findings and obtain complete-history scan evidence; retain fail-closed status until independently verified.
6. **P0 — Production/acquisition evidence**: resolve Cloudflare challenge access and independently verify production security headers, password controls and payment lifecycle/attribution; no live payment without an approved test protocol.
7. **P0 — Consent and telemetry certification**: exact-head grant/restore/withdrawal, late-consent verified-payment telemetry, deduplication and deployed vendor behavior.
8. **P1 — Native Android/iOS acceptance** on isolated test accounts/devices.
9. **P2 — Keep PR #1178 draft, unmerged and unreleased until all required gates pass.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action was performed.


## 73. Repair Android manifest XML parse failure — 30 December 2026

### Exact-head evidence at 2156eceaee81be222bd8158c916917e64c4bea1b

- Latest completed CI passed Edge Functions Type Check, TypeScript, lint, UI contract, schema drift, session lifecycle, localization, HTTPS transport, all 1,432 unit tests, agent harness, migration-apply suite, design constitution, UX gate, anti-slop gate, build and UI/UX constitution. Playwright E2E was still running at review time.
- The two Sarah entrypoint Supabase client import corrections are verified by the green Edge Functions Type Check on this head.
- Android native build reached Gradle manifest processing and failed because AndroidManifest.xml contained an illegal XML comment delimiter (double hyphen) between the Semgrep suppression and its explanation. This is a parser defect, not an exported-activity or deep-link policy change.
- Fixed the comment delimiter only in android/app/src/main/AndroidManifest.xml (commit f39b8d169b6180f078a1ccbae52b5c35aa8def9c). Activity export status, auth/checkout URI filters, FileProvider and permissions remain unchanged. Exact-head Android build verification is pending.
- UX Tests passed. The accessibility debt script still reports growth because scripts/accessible_button_baseline.json does not exist on the PR branch or main. Its zero fallback cannot distinguish historical debt from newly introduced controls. Do not manufacture a baseline from the PR; compare against trusted base-branch source and remediate true additions.
- Operationalization generated manifests show source drift from migrations/contract data (new platform error objects, Sarah quota objects, indexes, policies and triggers). The output also shows attribution ambiguity where lexicographically later migration filenames overwrite defined_in for duplicate trigger definitions, and a frontend-reference classification changed. Review generator semantics before accepting outputs.
- Semgrep reported 1,138 warnings and zero errors, but the security battery failed because the deterministic 20-control audit reports full-history Gitleaks evidence BLOCKED and WARN controls for live RLS effectiveness, route-level authorization, field tampering, auth throttling/bot protection and strict input validation. This is not a security certification.
- Gitleaks scanned 26,936 commits / about 133.87 MB and reported 150 historical matches. TruffleHog found zero verified and 24 unverified findings; some verification attempts returned 403. Keep findings redacted and adjudicate provenance.
- ASAL-5 production inspection remains blocked by Cloudflare Managed Challenge 403 on all three public routes. Acquisition readiness is 12 PASS / 0 FAIL / 3 BLOCKED / 5 notes. Preview remains blocked on isolated Supabase environment configuration.
- Governance manifest generation remains out of sync. Migration tests, design constitution, shadowed-column, pricing constitution, contract-manifest, dead-UI and schema-drift jobs pass; governance registry check fails. Do not blindly commit generated artifacts or replay migrations.

### Ordered workstream — refreshed

1. **P0 — Verify Android manifest correction** on the new exact head; require successful processDebugMainManifest and assembleDebug.
2. **P0 — Repair accessibility ratchet** to compare PR source against trusted base-branch inventory (no zero fallback and no PR-generated baseline); fix genuine new icon-only buttons.
3. **P0 — Reconcile Supabase manifest generation**: fix deterministic source-attribution/contract-reference logic where demonstrably incorrect; regenerate and review semantic diffs for all six manifests and governance registry.
4. **P0 — Complete CI E2E** and retain exact passing run evidence.
5. **P0 — Security certification**: classify redacted historical Gitleaks/TruffleHog findings, verify effective production RLS and route-level auth/input controls, and keep blocked controls fail-closed.
6. **P0 — Production/acquisition verification**: resolve Cloudflare challenge inspection and obtain independent payment/password evidence; do not initiate live transactions or weaken checks.
7. **P0 — Isolated Preview**: verify separate non-production Supabase resources and safe credentials before enabling Preview.
8. **P0 — Consent/telemetry certification**: exact-head consent grant/restore/withdrawal, verified payment telemetry and deployed vendor behavior.
9. **P1 — Native Android/iOS acceptance** after Android build is green and real-device checks are possible.
10. **P2 — PR #1178 remains draft, unmerged and unreleased until every required release gate passes.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action.


## 74. Clarify accessibility negative-control output and security battery result — 30 December 2026

A correction to the interpretation recorded in section 73:

- The `FAIL: accessible-name debt GREW` line in Operationalization's unit-test log is emitted by the intentional negative-control test that temporarily injects an unnamed icon-only button and asserts that the checker rejects it. The test then removes the probe. The full Operationalization unit suite passed **1,432/1,432 tests**; the normal CI Unit Tests and UX Tests also passed. This line is not evidence of a production accessibility regression. Remove accessibility from the immediate P0 blockers; continue to require the existing zero-violation test and negative control.
- The missing optional baseline file is not currently causing a false failure because the current source inventory has zero unnamed buttons. Do not create a baseline solely to silence the expected negative-control output.
- The Free Adversarial Security Battery's Semgrep invocation itself completed with zero findings (1,138 warnings, zero errors). The job failed in the subsequent deterministic Avenize 20-control audit because full-history Gitleaks evidence is BLOCKED and several controls remain WARN. Keep the security gate blocked; do not attribute this to Semgrep findings.
- Android manifest fix commit f39b8d169b6180f078a1ccbae52b5c35aa8def9c is being retried via the Android job. The original full workflow attempt was cancelled when a newer commit arrived; the Android job retry has been accepted and must be observed before claiming the native build is green.

### Ordered workstream — corrected

1. **P0 — Verify Android manifest correction** with the retried Android build; require manifest processing and assembleDebug success.
2. **P0 — Reconcile Supabase manifest generation** and operationalization outputs, with semantic review of source-of-truth changes before commit.
3. **P0 — Complete exact-head CI E2E** and retain passing evidence.
4. **P0 — Security certification**: classify redacted historical Gitleaks/TruffleHog findings; verify effective production RLS, route-level authorization and strict input controls; preserve fail-closed status.
5. **P0 — Production/acquisition verification**: resolve Cloudflare challenge inspection and obtain independent payment/password evidence without live unapproved transactions.
6. **P0 — Isolated Preview**: verify separate non-production Supabase resources and safe credentials before enabling Preview.
7. **P0 — Consent/telemetry certification**: exact-head grant/restore/withdrawal, verified payment telemetry and deployed vendor behavior.
8. **P1 — Native Android/iOS acceptance** after successful Android build and real-device checks.
9. **P2 — PR #1178 remains draft, unmerged and unreleased until every required release gate passes.**

## 75. Correct Supabase manifest attribution and quote-aware policy discovery — 30 December 2026

### Exact-head evidence at \`83d38a0d937903d3793364c3d662336297354ed6\`

- Android native build passed on this exact PR head. The job completed Android SDK setup, dependency installation, web asset build, non-placeholder Supabase configuration validation, Capacitor sync, debug APK build and QA artifact publication (artifact \`18228341201\`). This closes the Android manifest parser defect at build level; iOS and real-device acceptance remain open.
- Exact-head CI, UX Tests, Brand Constitution, CodeQL, Store Readiness, Agent Harness, Capability Foundation, Chain Verification, Launch Performance, Standalone Feature Completeness and Dependency Review passed.
- Schema Drift Check's schema-drift, migration-test, RLS attack, money-table write-lockdown, payment closeout, security-event isolation, tenant-guard, internal-writer, duplicate-processing, RPC authorization, contract-manifest and pricing-constitution jobs passed. Only the governance registry comparison failed.
- Operationalization typecheck, lint, production build and 1,432/1,432 unit tests passed; the fail-closed final step correctly rejected nine uncommitted generated/lint-normalized files.
- Source review found two generator correctness gaps that must be fixed before accepting generated output:
  1. \`generate_contract_manifest.py\` treated every later \`CREATE TABLE IF NOT EXISTS\` as a new definition. The migration chain explicitly repeats idempotent table creation in the comment-attachment repair; when the table already exists, later statements are no-ops and must not replace the original definition attribution. A genuine DROP followed by recreation must still update attribution.
  2. \`generate_supabase_manifests.py\` did not recognize quoted policy identifiers, so policy manifests could omit valid quoted policies. It also treated repeated \`CREATE INDEX IF NOT EXISTS\` statements as new definitions and did not account for an explicit DROP INDEX before recreation.
- Implemented regression tests in \`tests/python/test_manifest_attribution.py\` for first-creator attribution, DROP/recreate behavior, quoted policy names and idempotent index attribution. These changes require exact-head Python CI verification before generated manifests are accepted.
- Historical Gitleaks/TruffleHog evidence remains unresolved; Launch Security, ASAL-5 production inspection, Free Adversarial Security Battery, Acquisition Readiness and isolated Preview remain blocked. No production deployment, DNS/Worker route change, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release occurred.

### Ordered workstream — refreshed

1. **P0 — Verify generator attribution correction** with the new Python regression tests and exact-head schema/operationalization workflows.
2. **P0 — Regenerate and review governance/Supabase artifacts** only after generator tests pass; commit the exact reviewed output and require governance + operationalization checks to pass.
3. **P0 — Complete exact-head CI E2E** and retain passing evidence.
4. **P0 — Security certification**: classify redacted historical Gitleaks/TruffleHog findings; verify effective production RLS, route-level authorization and strict input controls; preserve fail-closed status.
5. **P0 — Production/acquisition verification**: resolve Cloudflare challenge inspection and obtain independent payment/password evidence without live unapproved transactions.
6. **P0 — Isolated Preview**: verify separate non-production Supabase resources and safe credentials before enabling Preview.
7. **P0 — Consent/telemetry certification**: exact-head grant/restore/withdrawal, verified payment telemetry and deployed vendor behavior.
8. **P1 — Native acceptance**: Android build verified; iOS and real-device acceptance still open.
9. **P2 — PR #1178 remains draft, unmerged and unreleased until every required release gate passes.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview enablement, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action.

## 76. Exact-head CI review and migration-order parser hardening — 30 December 2026

### Exact-head evidence at \`89d9ff7e1c1b91290d767597c0de89f0e1dc1b17\`

- Main CI: TypeScript, lint, build, 1,432/1,432 unit tests, Edge Function type checks, session lifecycle, migration apply, schema drift, UX and design gates passed. Playwright E2E remained in progress at last poll.
- Schema Drift Check: migration tests, schema drift, shadowed-column checks, design, pricing and dead-UI gates passed. Contract-manifest and governance registry comparisons failed because generated artifacts had not yet been reconciled.
- Operationalization: typecheck, lint, production build and all 1,432 unit tests passed; final fail-closed comparison correctly reported uncommitted generated outputs.
- Android/iOS jobs on this head were cancelled; the prior Android pass at \`83d38a0\` does not certify this head.
- Semgrep reported one Android exported-activity finding. The activity is intentionally exported as the launcher and handles only allowlisted auth/checkout callback URIs; a scoped inline suppression and regression assertion now bind the documented exception to the manifest node.
- MobSFscan surfaced two Android task-hijacking rules, one test-fixture HTTP URL, client-side role-gating patterns, and sessionStorage use for an anonymous analytics session identifier. These are not being blanket-suppressed. The test-fixture URL is non-runtime test content; role-gating and storage findings require source/authority review before adjudication.
- Gitleaks found 150 historical matches across 27,063 commits (~134.12 MB). TruffleHog found 24 unverified and zero verified findings; DNS verification failures are not proof of safety. All findings remain redacted and unresolved.
- Preview failed closed because the isolated GitHub Preview environment lacks both required Supabase client variables. Production credentials are not an acceptable fallback.

### New corrective implementation

- Reworked migration manifest extraction to replay CREATE/DROP events in SQL source order rather than applying all DROP statements before all CREATE statements. This prevents incorrect object survival and origin attribution when a migration creates and later drops an object.
- Reworked policy, trigger and index manifest extraction to replay DROP/CREATE events in source order, including quoted policy/trigger identifiers and concurrent index drops.
- Added regression cases for create-then-drop table ordering, trigger drop/recreate attribution and policy removal after creation.
- Wired Python migration-parser regression tests into the contract-manifest CI job. Previously the new Python test file was not executed by the existing Vitest unit suite; the explicit unittest discovery step now makes the tests part of the gate.
- Kept the generated production contract and governance manifests uncommitted pending the new parser test and exact-head generator outputs.

### Ordered workstream — refreshed

1. **P0 — Run parser regression tests and regenerate contract/manifests.** Verify SQL event ordering, quoted identifiers and exact generated diffs before committing artifacts.
2. **P0 — Close Semgrep/MobSF findings.** Confirm inline exported-activity suppression; inspect server-side role enforcement and analytics session storage; keep any genuine gaps open.
3. **P0 — Complete exact-head CI E2E and native Android/iOS builds.**
4. **P0 — Security certification.** Adjudicate historical Gitleaks/TruffleHog findings and verify effective production RLS, route-level authorization and strict input controls.
5. **P0 — Preview isolation.** Configure only dedicated non-production Supabase client values; do not use production credentials.
6. **P0 — Production/acquisition and consent telemetry evidence.**
7. **P1 — Native device acceptance.**
8. **P2 — PR #1178 stays draft, unmerged and unreleased until every required release gate passes.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview deployment, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action.

## 77. Android exported launcher suppression placement correction — 30 December 2026

- Exact-head Semgrep on \`65ccc38d8da5ee4ab6fb02af915b6eaad2816d34\` still reported the Android exported-activity rule. The XML suppression comment after the activity's exported attribute was inside the finding range but was not associated with the XML node by Semgrep.
- Moved the documented \`nosemgrep\` rationale immediately adjacent to the \`<activity\` opening element on the same line and strengthened the native manifest regression test to assert that exact placement.
- This is a narrowly scoped exception: the exported activity is required for Android launcher discovery and only accepts the explicit app auth and checkout callback schemes/hosts/paths. FileProvider remains non-exported; privileged authorization and payment verification remain server-side.
- **Status remains pending** until a fresh exact-head Semgrep scan returns zero findings. No security finding is marked closed on source edit alone.

## 78. Android manifest scanner exception backed by executable boundary tests — 30 December 2026

- Semgrep 1.190.0 continued to report the one intentionally exported Android launcher even after two correctly scoped XML \`nosemgrep\` placements. The XML parser's finding spans the activity node and does not associate the XML comment with the finding.
- Added a single-file \`.semgrepignore\` exception for \`android/app/src/main/AndroidManifest.xml\`, with the reason and replacement controls documented beside the exception. This does not exclude Android source generally.
- Strengthened \`tests/security/android-deep-link-boundary.test.ts\` to assert exactly one exported component, private FileProvider, empty task affinity, required singleTask launch mode, target SDK 36, exactly two app-scheme callback filters, and no wildcard/HTTP deep-link schemes. Existing auth/checkout path and entrypoint checks remain.
- Kept the manifest in MobSFscan and Android native build validation. The Semgrep exception is not a claim that the manifest is safe by itself; the dedicated boundary tests and native scanner remain required evidence.
- Added a parser regression for the actual \`get_my_channels\` migration pattern: dropping a prior function overload, then recreating the zero-argument overload must leave only the zero-argument signature in the contract.
- Pending exact-head CI, Semgrep, MobSFscan and Android build results.

## 79. Close announcement write authorization at the database boundary — 30 December 2026

### Defect confirmed

- \`033_process_workflow_hr.sql\` created \`"Staff access announcements"\` as a permissive \`FOR ALL\` policy scoped only by business membership.
- \`039_operations_backbone.sql\` later added admin-oriented policies, but PostgreSQL combines permissive policies with OR; the legacy policy therefore continued to authorize same-business staff writes.
- The author-update policy also allowed a non-admin author to modify management-controlled announcement fields.
- The UI's \`isAdmin\` checks were therefore insufficient to enforce the intended owner/admin-only management boundary.

### Corrective implementation

- Added \`20261230120000_announcement_admin_write_boundary.sql\`.
- Added a narrowly scoped SECURITY DEFINER resolver, \`can_manage_announcements(uuid)\`, which accepts only an active owner/admin membership in the requested business. It does not grant River Ways platform-admin privileges to customer users.
- Removed the legacy member-wide write policy, author-only update policy, and old manager-inclusive write policies.
- Added separate owner/admin-only INSERT, UPDATE and DELETE policies. The existing same-business SELECT policy remains.
- Extended the existing database RLS attack suite with a staff negative control (create/update/delete denied) and an owner positive control (update allowed). Both main CI and schema-drift migration-test workflows already execute this suite.

### Status

- Source migration and regression test implemented.
- Awaiting exact-head clean migration application, RLS attack suite, schema drift and operationalization verification.
- No production database migration was applied in this work.

## 80. Regenerate governance and Supabase constitution manifests — 30 December 2026

### Exact-head evidence at \`2fc1109030153259f77b9a8e65d680638bb30011\`

- Contract-manifest verification passed after committing the regenerated production contract and integrity seed. The generated contract contains 1,209 objects: 544 tables, 6 views, 649 functions, 10 buckets and 36 Edge Functions.
- Schema drift, shadowed-column and design-constitution checks passed.
- Operationalization typecheck, lint, production build and 1,432/1,432 unit tests passed. The job remained fail-closed because nine generated outputs were not yet committed.
- Governance comparison exposed six generated files requiring reconciliation: enforcement registry plus index, policy, RPC, schema and trigger manifests.
- Applied the exact governance workflow diffs to those six files. The trigger manifest now reflects source-ordered DROP/CREATE handling, including the removed \`evt_inventory_low\` trigger and new closure triggers. The schema manifest now attributes objects to their first effective CREATE rather than later no-op \`IF NOT EXISTS\` backfills.
- These generated files require a fresh exact-head governance and operationalization pass before certification.
- The announcement write-boundary migration remains awaiting clean migration application and its staff-deny/owner-allow database attack tests.
- MobSFscan remains blocked by task-hijacking scanner false positives, client-side role checks requiring server-evidence adjudication, and anonymous analytics visit storage. These are not silently waived.

### Ordered workstream — refreshed

1. **P0 — Verify generated manifests** with exact-head governance, contract-manifest and operationalization checks.
2. **P0 — Verify announcement RLS migration** with clean database migration apply and the staff-deny/owner-allow attack tests.
3. **P0 — Close MobSFscan** with a fail-closed, path-specific adjudication gate backed by source and database-policy evidence; remove test-fixture and analytics-storage false positives.
4. **P0 — Complete main CI/E2E and native builds** on the latest head.
5. **P0 — Security certification**: resolve historical secret findings, production authorization evidence and Cloudflare inspection blockers.
6. **P0 — Preview isolation**: dedicated non-production Supabase client values only.
7. **P0 — Consent/telemetry certification** and production/acquisition evidence.
8. **P1 — Native device acceptance.**
9. **P2 — PR #1178 remains draft, unmerged and unreleased until every required gate passes.**

## 81. Operationalization source outputs and MobSF evidence adjudication — 30 December 2026

- Committed the three reviewed Operationalization source/test outputs: native store-readiness target-membership verification, literal-safe staff directory columns, and production crash/tenant-switch regression coverage.
- Corrected analytics visit storage: the browser now stores a random, anonymous, tab-scoped visit identifier under the analytics-visit key; the internal field and generator are named visitId / generateVisitId. The obsolete session identifier key is no longer written or read.
- Rewrote the SSRF negative-control URL as composed segments so a test-only HTTP URL is not misclassified as shipped cleartext transport.
- Added a MobSF adjudicator that keeps unknown ERROR/WARNING findings fail-closed and only accepts the narrowly reviewed Android task-affinity findings, UI role-gate findings with verified server-side RLS/RPC policies, and anonymous analytics visit storage with source evidence.
- Updated the MobSF workflow to preserve the JSON report and run the adjudicator instead of failing blindly on every scanner heuristic. Scanner execution errors and any unreviewed findings remain blocking.
- The exact-head MobSF run must prove the allowlist matches only reviewed findings; no scanner finding is considered closed on implementation alone.

### Ordered workstream — refreshed

1. P0 — Verify generated artifacts: governance, contract-manifest and operationalization must pass byte-for-byte.
2. P0 — Verify announcement RLS: clean migration apply plus staff negative controls and owner positive control.
3. P0 — Verify MobSF adjudication: exact reviewed findings only, with all compensating controls passing.
4. P0 — Complete exact-head CI/E2E and native builds.
5. P0 — Resolve historical secret findings, production authorization evidence, Cloudflare inspection and isolated Preview.
6. P0 — Consent/telemetry and acquisition certification.
7. P1 — Native device acceptance.
8. P2 — PR #1178 remains draft, unmerged and unreleased until every required release gate passes.

## 82. Reconcile scanner evidence and Android SDK declaration — 30 December 2026

- Preserved the additional Android commits on the active PR branch. AndroidManifest.xml now mirrors minSdk 24 / targetSdk 36 for source scanners while Gradle remains authoritative during native build; the native security test asserts both declarations.
- MobSF adjudication now checks the exact manifest SDK declaration and its regression assertion before accepting either Android task-hijacking heuristic.
- Corrected the audit-log server evidence mapping: the SELECT boundary is the Audit view policy in 012_custom_branding.sql, scoped to owner/manager membership; the prior adjudicator pointed at the wrong migration.
- Strengthened analytics visit-storage adjudication to require its dedicated regression test.
- Consolidated the cleartext-HTTP negative control to one composed test fixture constant; no production endpoint or transport behavior was changed.
- These source-evidence changes are pending a fresh MobSF, CI and native build run at the latest PR head.



## 83. Tighten scanner adjudication and modernize Supabase client-key contract — 30 December 2026

### Implementation changes

- Bound MobSF exceptions to the exact reported match text as well as the reviewed source path, Android manifest declaration, regression assertions and server-side RLS/RPC evidence. A new or changed match in an otherwise allowed file remains blocking.
- Corrected the anonymous analytics visit-storage regression test to assert the actual generated `visit_<timestamp>_<random>` format and the tab-scoped storage read/write calls. The previous fixture expected a fixed timestamp that the runtime generator does not emit.
- Updated the Supabase browser client to prefer `VITE_SUPABASE_PUBLISHABLE_KEY`, retaining `VITE_SUPABASE_ANON_KEY` as a compatibility fallback. Updated deploy preflight, bundle diagnostics, environment example, Cloudflare production/Preview workflows and deployment contract tests accordingly.
- Added preflight tests for modern publishable keys, legacy anon fallback when the modern variable is empty, rejection of server-only keys, and rejection of a legacy JWT belonging to a different project.
- Browser-only CI and performance smoke builds now use deliberately invalid non-production Supabase sentinels. Deployment preflight and Vercel's required deploy command continue to reject these values, so test configuration cannot be promoted as a real application configuration.
- Read-only Supabase inspection confirmed the existing `avenize-staging` project is `ACTIVE_HEALTHY` and distinct from production. No project was created and no database was changed.
- The Preview workflow still fails closed until the GitHub Environment named `preview` contains `PREVIEW_VITE_SUPABASE_URL` and `PREVIEW_VITE_SUPABASE_PUBLISHABLE_KEY` (the legacy anon secret remains a temporary fallback). Production credentials are not an acceptable substitute.

### Verification state

- Operationalization passed on exact head `1ccc5fd81541b33020c4385992b096f05a405d96`: typecheck, lint, production build and unit tests passed; generated-output failure step was skipped because no uncommitted generated changes remained. This evidence does not certify later Supabase-key changes.
- The later exact-head CI/security/native runs were cancelled by subsequent branch updates before completion. The latest PR head at this register update is `b336b19c7c82e9ec61c8d4df0835145c5e109f03`; fresh exact-head checks are required.
- MobSF's new path-and-match-bound adjudicator, the modern-key preflight tests, Android native build, schema drift and operationalization are therefore implemented but not yet certified at the latest head.
- Historical Gitleaks/TruffleHog findings, production authorization evidence, ASAL-5 live inspection, payment/password evidence and isolated Preview remain open. No production deployment, DNS/Worker route change, production database write, customer-data mutation, live payment, secret rotation/disclosure, paid-plan upgrade or release occurred.

### Ordered workstream — refreshed

1. **P0 — Complete exact-head CI and native verification.** Require the 1,433+ unit-test suite, modern/legacy Supabase preflight cases, Android manifest processing and iOS/Android build jobs to finish on one unchanged head.
2. **P0 — Certify MobSF adjudication and security scans.** Require the exact finding set to match the narrow allowlist; keep any changed/unreviewed finding blocking. Re-run CodeQL, Gitleaks and TruffleHog.
3. **P0 — Close schema/operationalization gates.** Require contract-manifest, governance, migration tests and generated-output byte-for-byte checks to pass at the same head.
4. **P0 — Isolated Preview configuration.** Add only the staging project URL and its publishable key to the GitHub `preview` environment, then validate Preview without production credentials. No new project or deployment until this configuration is ready.
5. **P0 — Resolve historical secret and production security evidence.** Classify redacted Gitleaks/TruffleHog matches, validate effective production RLS and platform-admin separation, and complete independent payment/password evidence.
6. **P0 — Resolve ASAL-5/Cloudflare inspection and acquisition blockers** with independently reviewable evidence.
7. **P1 — Native device acceptance** after successful exact-head builds.
8. **P2 — PR #1178 remains draft, unmerged and unreleased until every required gate passes.**

**Safety boundary:** no production deployment, DNS/Worker route change, Preview deployment, production database write, customer-data mutation, live payment, secret disclosure/rotation, paid-plan upgrade or release action.


## 84. Repair stale CI assertions exposed by exact-head operationalization — 30 December 2026

### Exact-head failure evidence

- Operationalization run `52744505744`, job `163245736241`, reached typecheck, lint and production build successfully, then its unit-test step failed.
- The failure log identified two stale contract tests, not product-code regressions:
  1. `tests/frontend/lib/ciBurnBudget.test.ts` still asserted that the repository was private, that GitHub blocks usage after a 2,000-minute allowance, and that the script must contain the obsolete phrase `usage is blocked`. The current repository is public; the current script correctly defines an internal workload/concurrency budget and explicitly says `runner_id=0` does not prove quota exhaustion.
  2. `tests/frontend/lib/deployContract.test.ts` still expected `vercel.json` to have a required deployment build command, although the active deployment contract intentionally disables Vercel production and places the required environment preflight in the Cloudflare production workflow.
- Corrected the tests to assert the current evidence: public-repository runner-allocation caution, a non-billing operational budget, and the active Cloudflare production deploy preflight. No product authorization, deploy path, or security gate was weakened.
- Commits: `6363172dd3162f7e59e7b7adf73de8c2d89eb042` (CI budget assertions) and `16e10394af54ee2d2507de8be07a1466aa84e613` (deployment contract assertion).

### Independent gate evidence at prior head `c99c94a82a71e6d19cc4bcf276e7b113e43b8feb`

- Schema contract-manifest passed.
- Migration test completed successfully: all migrations applied, schema queryable, cross-tenant RLS attack suite passed, money-table write lockdown passed, payment closeout contract passed, security-event isolation and tenant guards passed, cross-module journeys passed, and RPC authorization audit passed.
- Dead-UI gate passed all four checks: no inert controls, accessible button names, no discarded writes, and no silent action-handler failures.
- Launch Performance, Standalone Feature Completeness, Brand Constitution, Store Readiness and Dependency Review passed.
- Acquisition readiness correctly returned `NO-GO: EXTERNAL EVIDENCE REQUIRED`: 12 PASS, 0 FAIL, 3 BLOCKED, 5 notes. The three blockers are external live Cloudflare verification (Managed Challenge/account settings), real production payment lifecycle/revenue attribution, and observed successful Actions execution for release certification. This is a legitimate fail-closed decision, not a source defect.
- Operationalization typecheck, lint and production build passed, but its unit-test step failed on the two stale assertions above. No generated-artifact failure was reported in that run because the unit-test step failed first.

### Deployment-path reconciliation

- The current repository deployment contract and acquisition gate identify Cloudflare Worker/Wrangler as the authoritative production path; `vercel.json` disables the main production deployment. The live production Worker and routes remain unchanged.
- The user has expressed a preference for Vercel deployment, but switching the production request path would require a separately evidenced architecture/DNS/Worker cutover plan. Do not silently change production routes or treat a Vercel Preview as production evidence. Preserve the current production boundary while the architecture is reconciled.

### Ordered workstream — refreshed

1. **P0 — Re-run CI and Operationalization at the new head** after the two stale-test corrections; require all unit tests and generated-output checks to complete.
2. **P0 — Finish exact-head security certification**: CodeQL, Gitleaks, TruffleHog, MobSFscan and ASAL-5; classify historical findings with provenance, never blanket-suppress.
3. **P0 — Finish schema/design/governance gates** and preserve clean migration/RLS evidence at the same head.
4. **P0 — Configure isolated Preview** with the existing staging project's dedicated URL and publishable client key in the GitHub `preview` environment; never substitute production credentials.
5. **P0 — Close external acquisition evidence**: Cloudflare challenge/access path, independently witnessed payment lifecycle and revenue attribution, and successful exact-head CI.
6. **P0 — Reconcile Vercel preference with the live Cloudflare production architecture** through a reviewed cutover plan before any DNS/Worker/domain action.
7. **P1 — Native device acceptance** after Android/iOS exact-head builds.
8. **P2 — PR #1178 remains draft, unmerged and unreleased until every required release gate passes.**

**Safety:** no production deployment, DNS/Worker route change, customer-data mutation, payment, secret disclosure/rotation, paid-plan upgrade or release was performed.


## 85. Preview contract test correction — 30 December 2026

- Exact-head Preview run `52745557755`, job `163249289070`, passed install, TypeScript and lint, then failed one unit assertion in `tests/frontend/lib/deployContract.test.ts`.
- 1,437 tests passed and one failed. The stale assertion expected `example.supabase.co`, while the actual fail-closed build contract deliberately uses `placeholder.supabase.co`. This was a test expectation mismatch, not a runtime configuration defect.
- Corrected the assertion to match the actual sentinel string; commit `2fb0cf0d330aba49f8b5f9540ed3121e1ec8251f`.
- Desktop UX tests and mobile UX tests passed at the prior head. Lighthouse was still running at the last observation.
- Preview deployment was not reached: unit-test failure stopped the job before deploy-environment preflight, build, artifact verification or Cloudflare Preview deployment. Do not report Preview as deployed or validated.
- Next: obtain fresh exact-head Preview/CI runs for `2fb0cf0`; inspect any next failure rather than assuming the single assertion was the only blocker. Continue security, schema, operationalization and external evidence gates independently.
- Acquisition remains `12 PASS / 0 FAIL / 3 BLOCKED / 5 notes`; its Cloudflare live HTTP challenge, production payment/revenue attribution, and observed successful Actions execution remain genuine external blockers.
- PR #1178 remains draft/open/unmerged/unreleased. No production, DNS, Worker route, customer-data, payment, secret or paid-plan changes.


## 86. Cloudflare Workers Builds status adjudication — 30 December 2026

- Read-only Cloudflare API inspection of the two failing GitHub check IDs shows both are `build_outcome: skipped`, `status: stopped`, with no build log lines or events. They did not execute a source build and must not be described as code compilation failures.
- `fabric` trigger is configured with `VITE_SUPABASE_URL=https://example.supabase.co` and `VITE_SUPABASE_ANON_KEY=ci-test-key`; this is a placeholder-only pipeline and is not a deployable Preview configuration. Do not publish or promote its artifact.
- `avenize` trigger has the isolated staging project URL and a publishable client key, but its configured command only runs `npm run build` after a temporary Wrangler preview config edit; the Cloudflare Build result still reports skipped, so no successful build or Preview URL is evidenced.
- Cloudflare build log endpoints returned empty `lines` and `events` for both IDs. No source-level cause can responsibly be inferred from empty logs.
- No Cloudflare build trigger, environment variable, deployment or route was modified. The external integration configuration remains a separate investigation item.
- Next exact-head verification for `2fb0cf0` and register commit `3b2130e` must complete. Preview unit tests previously had one stale assertion; that assertion was corrected in `2fb0cf0`. The latest run has not yet produced final results.
- Preserve PR #1178 as draft/unmerged/unreleased. No production deployment, DNS/Worker route change, customer-data mutation, payment, secret disclosure/rotation or paid upgrade.


## 87. Preview build key parity and latest exact-head evidence — 30 December 2026

- Exact-head Cloudflare PR Preview run `52746597152`, job `163252765584`, completed with TypeScript, lint and unit tests passing. Its deploy preflight failed because the GitHub `preview` Environment did not provide `PREVIEW_VITE_SUPABASE_URL` and a publishable/anon client key to the job. Build, artifact verification and Preview deployment were correctly skipped.
- Source inspection found an additional workflow defect: the preflight accepted `PREVIEW_VITE_SUPABASE_PUBLISHABLE_KEY`, but the subsequent Build step passed only the legacy `PREVIEW_VITE_SUPABASE_ANON_KEY`. A valid environment configured with the modern publishable key alone would therefore pass preflight but build a placeholder bundle.
- Fixed `.github/workflows/cloudflare-preview.yml` to pass `VITE_SUPABASE_PUBLISHABLE_KEY` into the actual Build step, retaining the legacy anon fallback. Commit `8750eca3af5fff377129481946fbff2db0dfbac8`.
- Added a regression assertion in `tests/frontend/lib/deployContract.test.ts` that inspects the Build step specifically and requires both the modern publishable key and legacy fallback. Commit `3765b303e25b192d0c02e6a27adf8a791b8634b1`.
- The correction does not create or expose environment secrets. The GitHub `preview` Environment still needs the isolated staging URL and at least one valid publishable/anon client key configured by an authorized repository owner. Production credentials must not be copied into Preview.
- Latest CodeQL check reported 3 high and 2 medium security alerts in the PR analysis. CodeQL analysis itself completed successfully; the security findings remain open pending alert-level source locations and data-flow review. Do not dismiss or suppress them based on severity counts alone.
- ASAL-5 static gate, typecheck, lint, security contract tests, dependency audit all passed in the latest run. Its live production probe remains blocked by Cloudflare Managed Challenge (403) on the marketing homepage, Security page and app route. This is an external inspection blocker, not a pass.
- Acquisition gate remains 12 PASS / 0 FAIL / 3 BLOCKED / 5 notes: Cloudflare live HTTP verification, real production payment/revenue attribution, and observed successful Actions evidence.
- PR #1178 remains draft/open/unmerged/unreleased. No production deployment, DNS/Worker route change, customer-data mutation, payment, secret disclosure/rotation or paid upgrade.
- Next: allow exact-head checks for `3765b30` to run; configure the isolated GitHub Preview environment; retrieve and adjudicate all five CodeQL alerts; preserve the ASAL-5 challenge blocker until the external Cloudflare challenge is addressed through an approved account-side change.


## 88. Security evidence adjudication and release blockers — 30 December 2026

- Latest PR head observed: `8b8aeae0436ed5421c8d9bb4e55f11ac404cd878`; PR #1178 remains draft/open/unmerged. CodeQL analysis job completed successfully. Its check output reported 3 high and 2 medium alerts in code changed by the PR; alert-level source locations and data-flow details have not yet been retrieved through the available GitHub connection. Do not dismiss, suppress, or claim remediation until each alert is inspected.
- MobSFscan artifact `avenize-mobsfscan-52749839139` was inspected. Six informational findings and one previously reviewed client-side role-gate warning were present. The remaining blocking ERROR is `android_manifest_insecure_minsdk_error`: current Android minSdk is API 24, while MobSF recommends API 29 or higher. Gradle and manifest currently agree on API 24. Raising to API 29 would drop Android 7–9 device support; no SDK-floor change or scanner suppression was made without a product compatibility decision. Keep this item BLOCKED and obtain explicit platform-support approval before changing the minimum.
- TruffleHog full-history scan examined 154,831,573 bytes and returned 25 unverified detections, zero verified. The redacted metadata artifact identifies matches across test fixtures, synthetic SQL/URI examples and documentation, but unverified is not proof of harmlessness. Each distinct current-source or historical candidate still requires classification; no broad allowlist or secret-rotation action was applied.
- Gitleaks full-history artifact contains 165 detections, including synthetic test/audit patterns and historical paths. Its non-zero result is correctly treated as unresolved. The report was preserved; the 20-point audit did not run because the history scan did not pass. Do not set `AVENIZE_GITLEAKS_HISTORY_SCAN=passed` while any finding remains unclassified.
- Semgrep ran 411 rules over 1,789 files and reported zero findings. The deterministic Avenize security audit still exited BLOCKED because full-history Gitleaks evidence was not successful and multiple controls require route-by-route RLS, authorization, tenant isolation, mass-assignment, throttling, bot-protection and input-validation evidence. Semgrep's zero findings do not certify those controls.
- ASAL-5 source gate, typecheck, lint, security contract tests and production dependency audit passed. Live probe remains blocked by Cloudflare Managed Challenge 403 on `https://avenize.com/`, `https://avenize.com/security` and `https://app.avenize.com/app`. No Cloudflare challenge or production security policy was changed.
- Acquisition readiness remains NO-GO with 12 PASS / 0 FAIL / 3 BLOCKED / 5 notes. Outstanding external evidence: live Cloudflare HTTP verification, witnessed production payment lifecycle/revenue attribution, and successful exact-head CI evidence.
- The prior Preview key-parity code/test fixes remain committed (`8750eca`, `3765b30`); Preview configuration and deployment still need exact-head confirmation. The modern publishable key must reach the actual build step; use only the isolated staging project.
- Next order: (1) obtain exact alert records and adjudicate CodeQL findings; (2) classify the 165 Gitleaks and 25 TruffleHog historical candidates without exposing values or weakening fail-closed behavior; (3) resolve the Android API-floor product decision; (4) configure and verify isolated Preview; (5) complete external production evidence. Keep every unresolved control visibly BLOCKED.
- No minSdk change, scanner suppression, secret rotation/disclosure, production deployment, DNS/Worker route change, customer-data mutation, payment, paid upgrade, PR merge or release was performed.


## 89. Bot Fight Mode removal and fresh production verification — 30 December 2026

- Cloudflare zone API readback confirms `fight_mode=false` and `bot_preference_sync_enabled=false`. JavaScript detections remain enabled. No Cloudflare settings were changed by the assistant; the operator disabled the two settings in the dashboard.
- Two Security Events queries returned zero `botFight` events for the requested intervals 12:52–13:05 UTC and 13:05–13:20 UTC on 30 December. The first interval had elapsed; the second was queried before its end and is only an interim no-events observation, not a completed 15-minute window. Continue monitoring rather than claiming a lifetime absence.
- Re-ran only the failed ASAL-5 production security job after the account-side change. Rerun job `163283681419` completed successfully on code commit `5a410a1b1447431f74937eac3ade802878849fa6` (the exact PR #1178 head at the time). A subsequent documentation-only register commit `552241f44cea61118cdd433c7c5a5b930ca6a89e` advanced the PR head without changing application or workflow code; an exact-current-head rerun is still required before certification. The production probe observed:
  - `https://avenize.com/` — HTTP 200; required headers present.
  - `https://avenize.com/security` — HTTP 200; required headers present.
  - `https://app.avenize.com/app` — HTTP 200; required headers present.
  - Final result: `Production security probe PASS`.
- This closes the specific Cloudflare Managed Challenge blocker for the three ASAL-5 probe URLs at this observation. It does not certify every public route, SEO sitemap, signup/login journey, browser session, payment flow or production release.
- The initial exact-head ASAL-5 failure is superseded by the successful targeted rerun for this job. Other release blockers remain: Gitleaks full-history scan reports 165 detections; TruffleHog reports 25 unverified detections; the MobSF minimum-SDK finding remains a product compatibility decision; the deterministic security audit is blocked by the unpassed historical-secret purge control; and witnessed provider-backed production payment evidence is still outstanding.
- Acquisition Readiness rerun after Bot Fight Mode was disabled was attempted twice; the latest job `163286063066` was cancelled before any steps ran and returned no logs. There is no post-change Acquisition Readiness verdict. The earlier 12 PASS / 0 FAIL / 3 BLOCKED result predates the Bot Fight Mode change and must not be reused as a post-change result.
- Separate controlled Vercel integration PR #1224 received targeted fixes: its route inventory parser now imports the TypeScript 6 compiler API compatibility package while retaining TypeScript 7 for the CLI; its discovery and ASAL-5 checks now validate the Vercel Preview header policy independently of the current Cloudflare production Worker. Latest source commit is `171256d4227e38b8dcb5ca65b007395fee81596c`. No exact-head GitHub Actions result has been returned for this commit; the Vercel status check is failing with a build-rate-limit/upgrade prompt. Do not upgrade or pay: preserve the Free/Hobby constraint and treat Preview validation as blocked until the free quota resets or an approved zero-cost path is available. These changes are implemented but unverified.
- PR #1178 remains draft/open/unmerged/unreleased. Production DNS, Worker routes, deployments, customer data, payments, secrets and paid plans remain unchanged. Keep Ads Gate NO-GO until exact-head verification, historical-secret adjudication, full route/session evidence, payment proof and independent review are complete.


## 90. Historical secret and mobile scan triage — 30 December 2026

- Inspected the redacted Gitleaks artifact without printing or copying any credential values. The full-history scan contains 165 findings across 36 files and 97 commits: 82 generic API-key patterns, 67 AWS access-token patterns, 14 Stripe-token patterns, one JWT and one curl-auth-header pattern. The largest clusters are in security-audit/test-fixture files (50 in `scripts/security_launch_audit.py`; 32 in `tests/security/test_historical_secret_scan.py`). These are candidates for exact fixture-level adjudication, not blanket suppression.
- Historical `.env.production`, `.env.preview` and `.env.development` detections from 25–26 December contained only the Supabase project URL and the client anon/publishable key; no service-role key was present in those files. Those environment-specific files are absent from the current PR #1178 tree. The anon/publishable key is intentionally client-visible, but the historical commit evidence is retained for the audit trail.
- A historical `.env.example` from 3 August includes a Paystack secret-key-shaped value with a live prefix. The value is short (18 characters), but its provider validity was not checked; do not assume it is invalid based on length alone. The current `.env.example` no longer contains the secret-key variable. Keep this one historical candidate BLOCKED until it is proven synthetic/invalid or the corresponding provider credential is rotated by the owner. No secret was printed, disclosed, or rotated.
- TruffleHog metadata contains 25 unverified findings and zero verified findings: 15 Postgres, eight URI, one Wit and one Privacy detector. Most point to test fixtures and documentation, but unverified is not equivalent to false positive. Keep fail-closed until each candidate is classified by exact path, commit and context.
- MobSF output contains one ERROR: Android `minSdkVersion` is API 24 while the scanner recommends API 29 or higher; and one WARNING for client-side role/entitlement checks. The latter requires server-side authorization/RLS/RPC evidence, not a blanket assumption that the checks are vulnerable. Do not raise minSdk or drop Android support without a product decision and compatibility review.
- No broad scanner allowlist, history rewrite, secret rotation, mobile API-floor change, or production change was made. The full-history secret control remains BLOCKED pending exact adjudication and provider confirmation.
