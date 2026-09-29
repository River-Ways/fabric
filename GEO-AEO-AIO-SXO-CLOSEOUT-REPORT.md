# Avenize SEO / AEO / GEO / AIO / SXO Closeout Audit
Date: 2026-09-29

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
