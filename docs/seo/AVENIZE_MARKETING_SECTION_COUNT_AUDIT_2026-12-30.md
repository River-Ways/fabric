# Avenize Marketing Section-Count Audit — 2026-12-30

**Audit ID:** ACCR-SEO-01  
**Candidate inspected:** PR #1178, `seo/public-page-purpose-architecture-2026-12-29`, commit `91d945d228d44f449914d0bdebb7790ed1f79014`  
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
| Static pages meeting the six-section structural minimum | 36 |
| Static pages below the minimum | 2 |
| Component-driven URL entries inspected | 12 |
| Component-driven pages below the minimum | 1 (`/growth`) |
| **Total public content pages below the structural minimum** | **3** |
| Conversion/noindex routes requiring workflow rather than SEO-section audit | 3 (`/signup`, generic `/book`, `/knowledge`) |

**Current finding:** Three public content pages fail the structural minimum: `/resources`, `/resources/odoo-alternative-african-smes` and `/growth`. The legacy `/security` static artifact has six heading-led sections structurally, but it is a stale delivery-path problem: Vercel redirects it to the canonical security answer while the Cloudflare Worker static manifest still includes it.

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
| `/answers/who-is-avenize-for` | 4 | 7 | 492 | 1 | PASS — add a business-types/readiness section to match the page-specific architecture |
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
| `/resources/business-operating-system` | 1 | 6 | 260 | 1 | PASS minimum; improve semantic section wrappers and content depth |
| `/resources` | 3 | 4 | 226 | 1 | **FAIL — add at least 2 meaningful H2 sections; 3 preferred** |
| `/resources/odoo-alternative-african-smes` | 1 | 5 | 251 | 1 | **FAIL — add at least 1 meaningful H2 section; 2 preferred, with evidence-backed local claims** |
| `/security` (legacy static artifact) | 2 | 6 | 177 | 1 | PASS structurally; redirect on every origin to `/answers/avenize-security` and stop serving the legacy artifact |

### Required content and architecture fixes

1. **Resources hub:** add meaningful sections for diagnose, discover/market research, plan/decision, measure/finance and learn/operating-system guides. Use existing relevant resources and internal links; do not invent resources that do not exist.
2. **Odoo alternative for African SMEs:** add evidence-backed sections on SME operating requirements, local currency/tax/payment/support checks and a practical migration/selection checklist. Keep competitor statements factual, dated and sourced; do not claim unsupported Avenize parity.
3. **Growth Tools:** add at least two substantive regions (three preferred) covering growth planning, audience/market questions, interpretation of user-entered calculations, limitations and privacy. Do not fabricate market benchmarks.
4. **Who is Avenize for?:** the structural score passes, but add a clear business-types/readiness section to satisfy the page-specific architecture exactly.
5. **Pricing:** the section count passes. Its actual plans, price, limits, billing, tax and benefits must still be reconciled with the canonical entitlement/payment implementation before release. Do not add unsupported plan claims.
6. **Business Operating System guide:** the heading-led score meets the minimum, but the page is only 260 words and uses one large `<section>` wrapper. Review for substance and split heading blocks into semantic sections if the content warrants it.
7. **Legacy security artifact:** Vercel redirects `/security` to `/answers/avenize-security`; the Cloudflare Worker still lists `/security` in `STATIC_MARKETING_PAGES`. Remove the stale artifact from the Worker manifest and redirect it there too, or prove Cloudflare is no longer an active delivery path.

## 4. Component-driven page families

These counts are source-level JSX counts. Dynamic page families represent multiple URLs.

| URL / component | URLs | Section tags | H2 | H3 | H1 | Structural result |
|---|---:|---:|---:|---:|---:|---|
| `/growth` — `GrowthTools.tsx` | 1 | 4 | 2 | 1 | 1 | **FAIL — add at least 2 substantive regions; 3 preferred** |
| `/industry/:slug` — `IndustryPage.tsx` | 4 | 7 | 8 | 2 | 1 | PASS |
| `/privacy` — `Privacy.tsx` | 1 | 11 | 11 | 0 | 1 | PASS |
| `/terms` — `Terms.tsx` | 1 | 16 | 16 | 0 | 1 | PASS |
| `/contact` — `Contact.tsx` | 1 | 6 | 5 | 1 | 1 | PASS |
| `/cookies` — `CookiePolicy.tsx` | 1 | 7 | 7 | 3 | 1 | PASS |
| `/knowledge` — `HelpCenter.tsx` | 1 | 4 | 3 | 2 | 1 | NOINDEX — not an indexable marketing page until verified |
| `/signup` — `Signup.tsx` | 1 | 0 | 2 | 0 | 1 | CONVERSION FLOW — audit six workflow/decision regions in browser, not SEO sections |
| `/book` | 1 | redirect | — | — | — | CONVERSION ROUTE — generic route must redirect to contact |

The 4 industry URLs share one page component and must still be individually checked for unique content, title, canonical, metadata and correct sector-specific copy. A single component's section count does not prove all four rendered variants are complete.

The legacy static artifact `public/security/index.html` is listed in the static-page table (2 section tags, 5 H2 headings, 177 words). Vercel redirects `/security` to `/answers/avenize-security`; the Cloudflare Worker still includes `/security` in its static-page manifest, so the old artifact may still be served through that path. It must be removed from the Worker manifest and redirected consistently.

## 5. Scope and sitemap reconciliation

- The 50-URL architecture baseline is the full audit scope.
- The 37 static pages changed by PR #1178 were counted individually; the additional legacy `public/security/index.html` artifact was counted separately.
- Twelve component-driven URL entries were checked at source level; three are conversion/noindex cases and must be validated as workflows rather than SEO pages.
- PR #1211 independently removes `/signup`, `/book`, `/knowledge` and `/security` from the integration candidate sitemap, leaving 46 canonical URLs. That sitemap correction is source-implemented but its exact-head test and rendered verification are still pending.
- Do not treat sitemap membership as proof of content quality, and do not include authenticated application routes in the public sitemap.

## 6. Remaining rendered/browser audit

Before this audit can be certified:

1. Run the 50-URL inventory against the exact integrated Vercel Preview, not just the SEO branch.
2. Capture raw and rendered title, description, canonical, robots, H1/H2/H3, main word count, section count and section text.
3. Verify that navigation/footer/cookie/CTA elements are excluded from section count.
4. Verify each page's six meaningful sections by content, not tag count alone.
5. Verify all four industry variants individually.
6. Verify conversion flows for signup, contact and business-specific booking as user journeys.
7. Verify Vercel and Cloudflare route parity, especially `/security`, `/book`, app-host redirects and unknown static paths.
8. Verify mobile viewport, accessibility, CTA destination and consent-aware conversion tracking.
9. Re-submit the corrected canonical sitemap to Search Console and reconcile indexing after deployment.

**Status:** Source-level audit completed for all 50 URL entries / 38 static files and 12 component-driven URL entries. Three public content pages are below the structural minimum. Rendered/browser audit and content remediation remain OPEN. This report is not a release certificate.
