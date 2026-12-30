# Avenize Marketing Section-Count Audit — 2026-12-30

**Audit ID:** ACCR-SEO-01  
**Content source inspected:** PR #1178, `seo/public-page-purpose-architecture-2026-12-29`, commit `6df407d352aac17220120cacd23eb663abe8a247`. **Current candidate head:** `8b8aeae0436ed5421c8d9bb4e55f11ac404cd878` (subsequent changes are CI/workflow/scanner/test-only; the audited page content has not changed).  
**Specification:** `docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md`  
**Audit type:** Source-level structural audit; not browser/rendered certification.

## 1. Acceptance rule and counting method

Every substantive public marketing page needs at least **six meaningful page-specific content sections**, with seven preferred where useful. The H1 hero is counted as one content section; each top-level H2 block is counted as one additional section. H3s are subsections, not separate top-level sections. The number of literal `<section>` wrappers is recorded separately because multiple H2 sections can be nested inside one wrapper.

Navigation, header, footer, cookie banner and repeated generic CTA strips do not count. Signup, booking and contact are conversion/service journeys; their decision-support or workflow regions must be audited as rendered UI rather than padded with SEO paragraphs. Legal pages use substantive legal clauses/sections.

This is a structural proxy, not proof that every section is useful. Content uniqueness, evidence, rendered DOM, visible CTAs, accessibility and mobile layout require separate review.

## 2. Executive result

| Area | Result |
|---|---:|
| Public URL architecture baseline | 50 URLs |
| Static HTML pages inspected | 38 |
| Changed static pages in SEO PR #1178 | 37 |
| Static pages meeting the six-section structural minimum | 38 |
| Static pages below the minimum | 0 |
| Component-driven URL entries inspected | 12 |
| Component-driven pages below the minimum | 0 |
| **Total public content pages below the structural minimum** | **0** |
| Conversion/noindex routes requiring workflow rather than SEO-section audit | 3 (`/signup`, generic `/book`, `/knowledge`) |

**Current finding:** After the content updates on SEO PR #1178, all 38 static HTML pages meet the six-section structural minimum. The indexable component-driven marketing pages also meet it, including `/growth`. The legacy `/security` artifact is structurally sufficient but remains a stale delivery-path problem until Cloudflare and Vercel redirect consistently.

## 3. Static HTML page-by-page results

Columns: literal `<section>` wrappers / heading-led section score (H1 + H2) / main-content word count / H1 count. Structural minimum is a score of at least six.

| Page | Section tags | H1+H2 score | Words | H1 | Structural result |
|---|---:|---:|---:|---:|---|
| `/alternatives` | 8 | 8 | 437 | 1 | PASS |
| `/alternatives/asana` | 8 | 8 | 585 | 1 | PASS |
| `/alternatives/clickup` | 8 | 8 | 595 | 1 | PASS |
| `/alternatives/hubspot` | 8 | 8 | 468 | 1 | PASS |
| `/alternatives/monday` | 8 | 8 | 597 | 1 | PASS |
| `/alternatives/odoo` | 8 | 8 | 591 | 1 | PASS |
| `/alternatives/salesforce` | 8 | 8 | 588 | 1 | PASS |
| `/alternatives/zoho` | 8 | 8 | 466 | 1 | PASS |
| `/answers` | 8 | 8 | 365 | 1 | PASS |
| `/answers/avenize-security` | 8 | 8 | 346 | 1 | PASS |
| `/answers/avenize-vs-crm` | 8 | 8 | 362 | 1 | PASS |
| `/answers/business-operating-system` | 8 | 8 | 359 | 1 | PASS |
| `/answers/multi-subsidiary` | 8 | 8 | 328 | 1 | PASS |
| `/answers/replace-multiple-business-apps` | 8 | 8 | 319 | 1 | PASS |
| `/answers/what-is-avenize` | 7 | 8 | 617 | 1 | PASS |
| `/answers/who-is-avenize-for` | 5 | 8 | 619 | 1 | PASS — business-types/readiness section added |
| `/compare` | 8 | 8 | 393 | 1 | PASS |
| `/compare/avenize-vs-asana` | 8 | 8 | 661 | 1 | PASS |
| `/compare/avenize-vs-clickup` | 8 | 8 | 634 | 1 | PASS |
| `/compare/avenize-vs-hubspot` | 8 | 8 | 651 | 1 | PASS |
| `/compare/avenize-vs-monday` | 8 | 8 | 632 | 1 | PASS |
| `/compare/avenize-vs-odoo` | 8 | 8 | 646 | 1 | PASS |
| `/compare/avenize-vs-salesforce` | 8 | 8 | 646 | 1 | PASS |
| `/compare/avenize-vs-zoho` | 8 | 8 | 488 | 1 | PASS |
| `/features/accounting` | 8 | 8 | 370 | 1 | PASS |
| `/features/automations` | 8 | 8 | 355 | 1 | PASS |
| `/features/crm` | 8 | 8 | 416 | 1 | PASS |
| `/features/finance` | 8 | 8 | 391 | 1 | PASS |
| `/features/inventory` | 8 | 8 | 350 | 1 | PASS |
| `/features/people` | 8 | 8 | 355 | 1 | PASS |
| `/features/projects` | 8 | 8 | 345 | 1 | PASS |
| `/features/tasks` | 8 | 8 | 343 | 1 | PASS |
| `/` (static marketing homepage) | 7 | 8 | 668 | 1 | PASS |
| `/pricing` | 3 | 7 | 281 | 1 | PASS structurally; commercial truth/benefit alignment remains a separate P0 release gate |
| `/resources/business-operating-system` | 7 | 8 | 456 | 1 | PASS — expanded into semantic sections |
| `/resources` | 6 | 7 | 409 | 1 | PASS — resource discovery sections added |
| `/resources/odoo-alternative-african-smes` | 7 | 8 | 559 | 1 | PASS — buyer checklist expanded; vendor claims remain date-qualified |
| `/security` (legacy static artifact) | 2 | 6 | 177 | 1 | PASS structurally; redirect on every origin to `/answers/avenize-security` and stop serving the legacy artifact |

### Remaining content-quality and release-truth checks

1. **Resources hub:** new sections for diagnosis, comparison and planning/measurement are implemented. Verify each link and ensure every guide it promotes exists and is useful.
2. **Odoo alternative for African SMEs:** the buyer checklist is expanded. Recheck Odoo vendor descriptions and regional terms before procurement; keep all competitor statements factual, dated and sourced, and do not claim unsupported Avenize parity.
3. **Growth Tools:** planning, audience/market questions and calculator limitations are implemented. Verify each calculation, input assumption and privacy statement; do not fabricate market benchmarks.
4. **Who is Avenize for?:** the business-types/readiness section is implemented; verify the role and access claims against current onboarding and server-side permissions.
5. **Pricing:** the section count passes. Its actual plans, price, limits, billing, tax and benefits must still be reconciled with canonical entitlements and the provider-backed payment lifecycle before release. Do not add unsupported plan claims.
6. **Business Operating System guide:** the guide has been expanded and split into semantic sections. Verify that the examples remain general and do not imply unverified Avenize functionality.
7. **Legacy security artifact:** Vercel redirects `/security` to `/answers/avenize-security`; PR #1211 removes the old Worker manifest entry and adds the matching Worker redirect. Exact-head tests and deployed origin parity still need to pass.

## 4. Component-driven page families

These counts are source-level JSX counts. Dynamic page families represent multiple URLs.

| URL / component | URLs | Section tags | H2 | H3 | H1 | Structural result |
|---|---:|---:|---:|---:|---:|---|
| `/growth` — `GrowthTools.tsx` | 1 | 7 | 5 | 7 | 1 | PASS — growth planning, market questions and limitations sections added |
| `/industry/:slug` — `IndustryPage.tsx` | 4 | 7 | 8 | 2 | 1 | PASS |
| `/privacy` — `Privacy.tsx` | 1 | 11 | 11 | 0 | 1 | PASS |
| `/terms` — `Terms.tsx` | 1 | 16 | 16 | 0 | 1 | PASS |
| `/contact` — `Contact.tsx` | 1 | 6 | 5 | 1 | 1 | PASS |
| `/cookies` — `CookiePolicy.tsx` | 1 | 7 | 7 | 3 | 1 | PASS |
| `/knowledge` — `HelpCenter.tsx` | 1 | 4 | 3 | 2 | 1 | NOINDEX — not an indexable marketing page until verified |
| `/signup` — `Signup.tsx` | 1 | 0 | 2 | 0 | 1 | CONVERSION FLOW — audit six workflow/decision regions in browser, not SEO sections |
| `/book` | 1 | redirect | — | — | — | CONVERSION ROUTE — generic route must redirect to contact |

The 4 industry URLs share one page component and must still be individually checked for unique content, title, canonical, metadata and correct sector-specific copy. A single component's section count does not prove all four rendered variants are complete.

The legacy static artifact `public/security/index.html` is listed in the static-page table (2 section tags, 5 H2 headings, 177 words). Worker manifest cleanup and redirect alignment are tracked in PR #1211; Vercel host routing and a live Preview probe are implemented in draft PR #1224. Exact-head Preview and deployed origin parity remain outstanding.

## 5. Scope and sitemap reconciliation

- The 50-URL architecture baseline is the full audit scope.
- The 37 static pages changed by PR #1178 were counted individually; the additional legacy `public/security/index.html` artifact was counted separately.
- Twelve component-driven URL entries were checked at source level; three are conversion/noindex cases and must be validated as workflows rather than SEO pages.
- PR #1211 independently removes `/signup`, `/book`, `/knowledge` and `/security` from the integration candidate sitemap, leaving 46 canonical URLs. That sitemap correction is source-implemented but its exact-head test and rendered verification are still pending.
- Do not treat sitemap membership as proof of content quality, and do not include authenticated application routes in the public sitemap.

## 6. Remaining rendered/browser audit

Before this audit can be certified:

1. Run the 50-URL inventory against the exact integrated Vercel Preview, not just the SEO branch. The updated browser smoke now enumerates 36 static SEO pages (including pricing) and nine indexable component page variants (Growth, four industries, Privacy, Terms, Contact and Cookies); it requires one H1 and the six-section floor at runtime. The Launch Performance and main CI build jobs now use only the existing non-production sentinels (`https://example.supabase.co` / `ci-test-key`) so test bundles do not silently embed `placeholder.supabase.co`; Vercel's deploy preflight rejects these sentinel values and still requires isolated Preview credentials.
2. Capture raw and rendered title, description, canonical, robots, H1/H2/H3, main word count, section count and section text.
3. Verify that navigation/footer/cookie/CTA elements are excluded from section count.
4. Verify each page's six meaningful sections by content, not tag count alone.
5. Verify all four industry variants individually.
6. Verify conversion flows for signup, contact and business-specific booking as user journeys.
7. Verify Vercel and Cloudflare route parity, especially `/security`, `/book`, app-host redirects and unknown static paths.
8. Verify mobile viewport, accessibility, CTA destination and consent-aware conversion tracking.
9. Re-submit the corrected canonical sitemap to Search Console and reconcile indexing after deployment.

**Status:** Source-level audit completed for all 50 URL entries / 38 static files and 12 component-driven URL entries. All indexable public content pages meet the six-section structural minimum on content source commit `6df407d352aac17220120cacd23eb663abe8a247`; current PR #1178 head is `8b8aeae0436ed5421c8d9bb4e55f11ac404cd878`, with intervening commits limited to tests/workflows/scanner configuration. Rendered/browser audit is implemented for 36 static pages plus nine component variants but remains unverified against an exact Vercel Preview: the Vercel Free deployment/API cap returned HTTP 402. Content-quality review and live origin parity remain OPEN. This report is not a release certificate.
