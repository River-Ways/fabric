# Avenize SEO / AEO / GEO / AIO / SXO Closeout Audit
Date: 2026-10-16 (updated audience and developer-process review)

## Scope
Public discovery and conversion foundation across the five agreed layers: SEO, AEO, GEO, AIO and SXO.

## Audit findings and fixes

| Area | Finding | Status |
|---|---|---|
| Crawlable HTML | Marketing homepage was React/Vite-rendered rather than a dedicated static HTML surface | FIXED in branch: static marketing HTML added and Cloudflare routes marketing root to it |
| Public feature architecture | Required feature pages were not all static/crawlable | FIXED in branch: CRM, Finance, Inventory, Accounting, People, Projects, Tasks and Automations HTML pages added |
| Public pricing | Pricing was primarily runtime React/Supabase content | FIXED in branch: public static pricing page added with current published 2026 founding prices and billing explanation |
| Security discovery | No dedicated public static security page | FIXED in branch |
| AI-readable facts | llms.txt existed but was refreshed to canonical Avenize facts and public URLs | FIXED in branch |
| Sitemap | Feature/security/guide URLs were missing | FIXED in branch; lastmod added for newly maintained URLs |
| Robots | Public crawler boundary existed but did not explicitly enumerate the new feature/security surfaces | FIXED in branch |
| AEO | Homepage lacked FAQ structured data on the static discovery surface | FIXED in branch |
| AIO | Breadcrumb structured data was missing from newly created static pages | FIXED in branch |
| GEO content | Odoo/African-SME evaluation page and Business Operating System explainer were missing as static discovery assets | FIXED in branch |
| Brand consistency | Two user-facing stale Fabric strings were found | FIXED in branch |
| Internal discovery | New static pages link into pricing, signup, comparisons, security and feature surfaces | FIXED in branch |
| App boundary | App host remains noindex and marketing host redirects auth/app entry paths to app.avenize.com | PRESERVED |

## Architecture decision

Avenize remains a Vite/React application. The public marketing origin now has a separate static HTML discovery layer served by the Cloudflare Worker, while the authenticated product remains the React SPA.

## Validation performed

- Repository audit performed against current main and a dedicated closeout branch.
- Static HTML files, robots, sitemap, llms.txt and Cloudflare routing were inspected directly.
- Existing public comparison/alternative/answer assets were inspected.
- Current pricing source in src/pages/Pricing.tsx was used for the published static pricing values.
- User-facing stale-brand matches were searched and corrected.
- Cloudflare worker logic was syntax/type-reviewed; standalone TypeScript compilation reported only the expected missing Cloudflare ExportedHandler type in the generic compiler environment and a target setting, not a syntax error.
- No production deployment claim is made for this branch.

## Not yet confirmable from repository-only work

1. Google Search Console sitemap submission.
2. Bing Webmaster sitemap submission and IndexNow key submission.
3. Search-engine indexing/noindex/canonical reports after deployment.
4. Cloudflare bot/security policy confirmation on the newly deployed static routes.
5. Production Core Web Vitals (LCP, CLS, INP) measurement.
6. Monthly 20-prompt AI citation-share baseline.
7. External authority placements: Reddit, G2, Capterra, Product Hunt, YouTube and third-party listicles.
8. Publication of any 250-person deployment case study until permission and source evidence are confirmed.
9. Founder author bio/entity consistency across LinkedIn/directories/GitHub.
10. DPA/GDPR/Nigeria Data Protection Act legal review.
11. Actual conversion measurements from visit to signup to business created to first value event to paid.

## Acceptance state

### SEO foundation
- Crawlable static marketing surface: PASS in branch
- Public clean URLs: PASS
- Robots AI crawler allowance: PASS
- Sitemap coverage: PASS in branch
- Canonical metadata on new pages: PASS in branch
- Public pricing/features/security: PASS in branch
- Schema: Organization, SoftwareApplication, FAQ and Breadcrumb coverage added
- Search Console/Bing submission: EXTERNAL GATE

### AEO
- Question-style H2s: PASS on new static pages
- Direct answer immediately below questions: PASS on new static pages
- FAQ structured data: PASS on homepage
- Comparison/table/step-list content: PASS on guide page
- Voice-answer style definitions: PASS on new explainer pages

### AIO
- Canonical Avenize entity: PASS on new public surfaces
- Machine-readable product facts: PASS
- llms.txt: PASS in branch
- Sitemap lastmod for maintained pages: PASS
- Public docs/answer surfaces: EXISTING + new static guides

### GEO
- Odoo/African SME evaluation surface: PASS in branch
- Comparison discovery surface: EXISTING
- Original research/case study: NOT CLAIMED until evidence/permission exists
- External mentions: EXTERNAL GATE
- Monthly AI prompt measurement: EXTERNAL GATE

### SXO
- Public pricing before signup: PASS in branch
- Clear signup CTA: PASS
- Security/privacy/terms links: PASS
- App/mobile product foundation: EXISTING
- Full production funnel verification: separate launch gate

## Branch
feat/seo-aeo-geo-aio-sxo-closeout

## Release rule
Do not call the five-layer standard production-complete until this branch is deployed through the authoritative Cloudflare path and live URL checks confirm:
- HTTP 200 static HTML for the homepage, pricing, security and all feature pages;
- correct robots.txt, sitemap.xml and llms.txt;
- app host noindex;
- no canonical or redirect errors;
- browser console clean;
- Core Web Vitals measured on production;
- external indexing/citation tracking configured.


## Update — inclusive audience and AI discovery (2026-10-16)

Avenize's public positioning must not imply that only business owners use the product. The consistent entity statement is: **Avenize is the Business Operating System for the people who run a business and the people who move its work forward.** Public discovery should name founders/owners, managers/team leads, employees/invited members and functional specialists; consultant/independent-professional language must remain qualified until the standalone account and billing model is confirmed.

Implemented on branch `feat/inclusive-discovery-and-ai-dev-guardrails`:
- Updated the static homepage's meta description and its visible + structured FAQ to answer whether Avenize is only for business owners.
- Updated the canonical `/answers/what-is-avenize` page with direct answers for employees, invited members and permission boundaries; added FAQPage structured data and social preview metadata.
- Updated `public/llms.txt` and `public/llms-full.txt` with the wider audience, role-appropriate experience principle and the rule that onboarding answers do not grant permissions.
- Added an explicit OAI-SearchBot group and aligned AI crawler groups with the public/private route boundary. robots.txt is a discovery control, not an authorization boundary.
- Refreshed sitemap lastmod values for the homepage and the answer page.
- Extended `scripts/verify_discovery_contract.py` so the actual static homepage artifact, inclusive audience facts, answer schema/social metadata and OAI-SearchBot private-path exclusions are checked.

## AI developer commit/process review (2026-10-16)

This is a repository-history review, not a claim that every local working tree or deployment was visible.

### Positive patterns to preserve
- Some recent fixes use unusually clear root-cause commit messages, describe the exact user impact, and include regression tests plus negative controls. The multi-user, private Ask Avenize conversation, and RPC-signature drift fixes are examples.
- The production contract correction improved a real verifier blind spot instead of merely documenting the false-green result.
- Some PR descriptions explicitly distinguish local verification from production deployment and call out when hosted Actions never allocated a runner.

### Process risks found
1. Commits `9090934` and `2eef261` changed the homepage directly on the default branch rather than through a reviewable feature PR. The first commit explicitly states hosted checks were unavailable before steps executed and asks for local/visual verification before deployment. This is transparent messaging, but the default-branch path still bypasses the review gate.
2. Multiple open PRs cover overlapping marketing work: #483 and #501 both concern the homepage/pricing redesign; #494 and #500 cover the static marketing shell and its reconciliation. Reconciliation PRs can be valid, but the superseded originals must be clearly labelled and closed once the chosen candidate is merged, otherwise reviewers can merge duplicate or stale implementations.
3. PR #504 (guided entry for owners, employees, specialists, managers and consultants) was open as a draft at review time. It needs to be integrated with public positioning and its actual membership/permission/billing semantics; a UI choice must not create a role or imply an unverified standalone subscription.
4. The SEO closeout itself was dated 2026-09-29 and correctly said it was not production-complete. It should not be cited as evidence of current indexing, live Core Web Vitals, Search Console/Bing submission or AI citation share.
5. The repository's documented GitHub Actions quota issue means an unallocated runner (zero steps) is not a test pass. Local test logs must identify the exact commit SHA and command; hosted CI should be described as unavailable until a runner actually executes.
6. Some earlier production contract gates reported green/unknown while live RPCs were missing or signature-drifted. The later fix is good evidence of learning, but every critical verifier needs its own negative test and live evidence before a release claim.

### Required developer workflow from now on
- Reconcile current main, local/uncommitted work, open PRs and deployment state before touching files.
- Make task changes on a bounded branch and submit a PR; no direct-to-main commits for ordinary work.
- Write acceptance criteria before implementation; run focused tests and then the relevant full local gate on the exact candidate SHA.
- Include negative controls for authorization, schema/contract and public/private discovery boundaries where feasible.
- Review diff scope and duplicate PRs before merging; close or mark superseded candidates explicitly.
- Record exact test commands, SHA, counts and logs. “Runner unavailable” is BLOCKED, not PASS.
- Merge only the tested candidate, deploy only through Cloudflare + Supabase production lanes, then independently verify production. If access is missing, report BLOCKED and the precise owner action required.
- Keep ledger states separate: IMPLEMENTED, TESTED, MERGED, DEPLOYED, PRODUCTION VERIFIED, CLOSED.

### Status boundary
The changes above are repository changes on a feature branch. They have not been merged or deployed by this report. Live crawler behavior, Search Console/Bing status, indexing, production visual behavior, Core Web Vitals and AI citation share remain unverified until the appropriate production and webmaster evidence is collected.


## Follow-up — deployment artifact gate and PR coordination (2026-10-16)

- Added `dist/answers/who-is-avenize-for/index.html` to `scripts/verify-cloudflare-build.mjs`. The deployment artifact gate now requires the audience answer page, validates its visible AEO/audience facts and canonical URL, and continues to enforce the existing social-preview metadata contract.
- Extended `scripts/verify_discovery_contract.py` to assert that the Cloudflare deployment artifact verifier includes the new audience page and audience-content check.
- To reduce accidental duplicate merges, the original homepage redesign PR #483 and original static-shell PR #494 were converted to draft and cross-linked to their current-main reconciliation candidates #501 and #500. The reconciliation candidates remain drafts. No overlapping marketing PR has been merged or closed before its replacement passes verification.
- Reviewed the current #508 GitHub Actions state: 16 workflow runs have failure conclusions; job-step metadata is empty and the job log endpoint returned `BlobNotFound`. This does not establish whether each failure is a quota/runner problem or a real workflow defect. Hosted CI remains BLOCKED/UNVERIFIED, not PASS.
- Local execution and production verification remain blocked in this environment: cloning the repository failed because `github.com` DNS resolution was unavailable, and the available GitHub Actions job metadata contained no runnable step evidence. Do not deploy or mark the PR ready until the approved no-cost local test path is run on the exact head SHA and the Cloudflare artifact/browser checks pass.
