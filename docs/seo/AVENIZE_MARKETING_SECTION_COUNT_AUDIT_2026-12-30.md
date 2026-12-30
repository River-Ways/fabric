# Avenize Marketing Section-Count Audit — 2026-12-30

**Audit ID:** ACCR-SEO-01  
**Candidate inspected:** PR #1178, `seo/public-page-purpose-architecture-2026-12-29`, commit `91d945d228d44f449914d0bdebb7790ed1f79014`  
**Specification:** `docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md`  
**Audit type:** Source-level structural audit; not browser/rendered certification.

## 1. Acceptance rule

Every substantive public marketing page needs at least **six meaningful page-specific sections**, with seven preferred where useful. Navigation, header, footer, cookie banner and repeated generic CTA strips do not count. Signup, booking and contact are conversion/service journeys; their decision-support or workflow regions must be audited as rendered UI rather than padded with SEO paragraphs. Legal pages use substantive legal clauses/sections.

This audit counts semantic `<section>` elements and heading-bearing sections in static HTML. For React route components it counts JSX section and heading elements in source. A heading-bearing section is a structural proxy, not proof that its content is meaningful. Rendered DOM, visible content, mobile layout and CTA behavior still require browser verification.

## 2. Executive result

| Area | Result |
|---|---:|
| Public URL architecture baseline | 50 URLs |
| Static HTML pages inspected | 38 |
| Changed static pages in SEO PR #1178 | 37 |
| Static pages meeting the six-section structural minimum | 32 |
| Static pages below the minimum | 6 |
| Component-driven URL families inspected | 12 |
| Component-driven pages below the six-section minimum | 1 (`/growth`) |
| Conversion/noindex routes requiring workflow rather than SEO-section audit | 3 (`/signup`, generic `/book`, `/knowledge`) |

**Current finding:** 7 public content pages fail the structural minimum: six static pages and the Growth Tools page. The old `/security` static artifact is also a host-routing discrepancy: Vercel redirects it to the canonical security answer, but the Cloudflare Worker static-page manifest still includes it and can serve the old two-section artifact. That must be reconciled across both delivery paths.

## 3. Static HTML page-by-page results

Columns: section wrappers / sections with H2-H3 / main-content word count / H1 count. A page passes the structural minimum when it has at least six substantive section regions; content quality and uniqueness remain separate review gates.

| Page | Sections | H2/H3 sections | Words | H1 | Structural result |
|---|---:|---:|---:|---:|---|
| `/alternatives` | 8 | 7 | 437 | 1 | PASS |
| `/alternatives/asana` | 8 | 7 | 585 | 1 | PASS |
| `/alternatives/clickup` | 8 | 7 | 595 | 1 | PASS |
| `/alternatives/hubspot` | 8 | 7 | 468 | 1 | PASS |
| `/alternatives/monday` | 8 | 7 | 597 | 1 | PASS |
| `/alternatives/odoo` | 8 | 7 | 591 | 1 | PASS |
| `/alternatives/salesforce` | 8 | 7 | 588 | 1 | PASS |
| `/alternatives/zoho` | 8 | 7 | 466 | 1 | PASS |
| `/answers` | 8 | 7 | 365 | 1 | PASS |
| `/answers/avenize-security` | 8 | 7 | 346 | 1 | PASS |
| `/answers/avenize-vs-crm` | 8 | 7 | 362 | 1 | PASS |
| `/answers/business-operating-system` | 8 | 7 | 359 | 1 | PASS |
| `/answers/multi-subsidiary` | 8 | 7 | 328 | 1 | PASS |
| `/answers/replace-multiple-business-apps` | 8 | 7 | 319 | 1 | PASS |
| `/answers/what-is-avenize` | 7 | 6 | 617 | 1 | PASS — minimum; seven preferred |
| `/answers/who-is-avenize-for` | 4 | 4 | 492 | 1 | **FAIL — add at least 2 meaningful sections** |
| `/compare` | 8 | 7 | 393 | 1 | PASS |
| `/compare/avenize-vs-asana` | 8 | 7 | 661 | 1 | PASS |
| `/compare/avenize-vs-clickup` | 8 | 7 | 634 | 1 | PASS |
| `/compare/avenize-vs-hubspot` | 8 | 7 | 651 | 1 | PASS |
| `/compare/avenize-vs-monday` | 8 | 7 | 632 | 1 | PASS |
| `/compare/avenize-vs-odoo` | 8 | 7 | 646 | 1 | PASS |
| `/compare/avenize-vs-salesforce` | 8 | 7 | 646 | 1 | PASS |
| `/compare/avenize-vs-zoho` | 8 | 7 | 488 | 1 | PASS |
| `/features/accounting` | 8 | 7 | 370 | 1 | PASS |
| `/features/automations` | 8 | 7 | 355 | 1 | PASS |
| `/features/crm` | 8 | 7 | 416 | 1 | PASS |
| `/features/finance` | 8 | 7 | 391 | 1 | PASS |
| `/features/inventory` | 8 | 7 | 350 | 1 | PASS |
| `/features/people` | 8 | 7 | 355 | 1 | PASS |
| `/features/projects` | 8 | 7 | 345 | 1 | PASS |
| `/features/tasks` | 8 | 7 | 343 | 1 | PASS |
| `/` (static marketing homepage) | 7 | 7 | 668 | 1 | PASS |
| `/pricing` | 3 | 2 | 281 | 1 | **FAIL — add at least 3 more meaningful sections; pricing truth must be reconciled first** |
| `/resources/business-operating-system` | 1 | 1 | 260 | 1 | **FAIL — expand or noindex/remove from sitemap** |
| `/resources` | 3 | 3 | 226 | 1 | **FAIL — add at least 3 meaningful sections** |
| `/resources/odoo-alternative-african-smes` | 1 | 1 | 251 | 1 | **FAIL — expand or noindex/remove from sitemap** |
| `/security` (legacy static artifact) | 2 | 2 | 177 | 1 | **FAIL if served; must redirect on every origin to `/answers/avenize-security`** |

### Required content fixes

1. **Pricing:** add the plan/currency context, plan comparison, exact feature and seat limits, billing/renewal/tax terms, plan-selection guidance, buyer FAQs and verified checkout/support explanation. Do not invent benefits or publish price/entitlement claims before ACCR-10/11 are reconciled.
2. **Who is Avenize for?:** add at least two distinct sections explaining role-specific workflows and how an invited employee/specialist gets the right access; maintain the existing owner/member boundary.
3. **Resources hub:** add meaningful resource categories, audience/search-intent paths, guide summaries, editorial/verification principles and next steps.
4. **Business operating system article:** expand beyond one section with definition, disconnected-work problem, operating model, records/relationships, use cases and evaluation criteria; otherwise remove from sitemap and noindex until ready.
5. **Odoo alternative African SMEs article:** expand with buyer fit, supported workflow comparison, implementation/localization considerations, total-cost questions, limits and evidence checklist; otherwise remove from sitemap and noindex until ready.
6. **Legacy security artifact:** Vercel `vercel.json` redirects `/security` to `/answers/avenize-security`, but `cloudflare/worker.ts` still lists `/security` in `STATIC_MARKETING_PAGES`. Remove the stale artifact from the Worker manifest and redirect there too, or prove Cloudflare is no longer an active delivery path before relying on the Vercel redirect.

## 4. Component-driven page families

These counts are source-level JSX counts. Dynamic page families represent multiple URLs.

| URL / component | URLs | Sections | H2 | H3 | H1 | Structural result |
|---|---:|---:|---:|---:|---:|---|
| `/growth` — `GrowthTools.tsx` | 1 | 4 | 2 | 1 | 1 | **FAIL — add at least 2 meaningful sections** |
| `/industry/:slug` — `IndustryPage.tsx` | 4 | 7 | 8 | 2 | 1 | PASS |
| `/privacy` — `Privacy.tsx` | 1 | 11 | 11 | 0 | 1 | PASS |
| `/terms` — `Terms.tsx` | 1 | 16 | 16 | 0 | 1 | PASS |
| `/contact` — `Contact.tsx` | 1 | 6 | 5 | 1 | 1 | PASS |
| `/cookies` — `CookiePolicy.tsx` | 1 | 7 | 7 | 3 | 1 | PASS |
| `/knowledge` — `HelpCenter.tsx` | 1 | 4 | 3 | 2 | 1 | NOINDEX — not an indexable marketing page until verified |
| `/signup` — `Signup.tsx` | 1 | 0 | 2 | 0 | 1 | CONVERSION FLOW — redirects from marketing host; audit six workflow/decision regions in browser, not SEO sections |
| `/book` | 1 | redirect | — | — | — | CONVERSION ROUTE — generic route must redirect to contact |


The 4 industry URLs share one page component and must still be individually checked for unique content, title, canonical, metadata and correct sector-specific copy. A single component's section count does not prove all four rendered variants are complete.

The legacy static artifact `public/security/index.html` is listed separately in the static-page table (2 sections, 2 headings, 177 words). Vercel redirects `/security` to `/answers/avenize-security`; the Cloudflare Worker still includes `/security` in its static-page manifest, so the old artifact may still be served through that path. It must be removed from the Worker manifest and redirected consistently.

## 5. Scope and sitemap reconciliation

- The 50-URL architecture baseline is the full audit scope.
- The 37 static pages changed by PR #1178 were all counted individually.
- The additional `public/security/index.html` legacy artifact was counted separately.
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

**Status:** Source-level audit completed for all 50 URL entries / 38 static files and 12 component-driven URL entries. Seven public content pages are below the structural minimum or served inconsistently. Rendered/browser audit and content remediation remain OPEN. This report is not a release certificate.
