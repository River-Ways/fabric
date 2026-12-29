# Avenize Search Demand Intelligence — Operating Specification

**Date:** 29 December 2026  
**Control branch:** seo/public-page-purpose-architecture-2026-12-29  
**Control PR:** #1178 (draft; not merged or released)  
**Status:** Method and evidence contract implemented in this workfile. Data-led execution is constrained by empty Search Console results. No paid keyword-research credits used.

## 1. Governing strategy

The user's original strategy is the source of truth:

1. Find the questions people ask.
2. Spot AI-style prompts.
3. Find comparison searches.
4. Catch searches ready to buy.
5. See non-brand traffic.
6. Prioritize high-impression / low-CTR opportunities as the fastest potential wins.

The operating system expands these into seven discovery engines without replacing the original intent: question intelligence; AI-prompt intelligence; comparison intelligence; purchase-intent intelligence; non-brand demand intelligence; search-performance intelligence; and competitor/emerging-trend intelligence.

Workflow: **discover demand → understand intent → validate opportunity → match real Avenize capability → improve/create the right page → measure qualified acquisition → repeat.**

## 2. Data-source hierarchy and evidence rules

1. **Google Search Console (first-party):** query/page impressions, clicks, CTR, average position, country, device, branded classification and date. Primary source for existing demand and quick wins.
2. **Google Analytics (first-party):** landing-page engagement, acquisition source, signup/lead events and conversion paths. Use only implemented and validated events; a page view is not a lead or customer.
3. **Observed Google SERPs:** result pages, People Also Ask, snippets, comparison formats and competing URLs. Record market, language, device and observation date.
4. **Observed AI answers and citations:** exact prompt, engine, date, whether Avenize is mentioned/cited, and which sources are cited instead. These are observations, not search-volume estimates.
5. **Trend and keyword datasets:** estimated search volume, monthly trend history, CPC and difficulty. Use only when available and credit-authorized; label third-party estimates as estimates.
6. **Customer language:** real support questions, sales conversations, onboarding friction and public discussions where collection is lawful and appropriate.

Evidence rules:
- Never invent search volume, trend growth, prompt frequency, ranking position, CTR benchmark or conversion.
- Separate observed data, third-party estimates, hypotheses and recommendations.
- An AI prompt dataset is not a log of prompts actually sent to ChatGPT. Do not convert prompt counts into traffic or revenue.
- Do not label a keyword “low CTR” without considering average position, SERP features, market, device and time window.
- Use query + page data to identify cannibalization; similar wording alone is not proof.
- No page may claim a product capability until verified in current product behavior, entitlements and test evidence.

## 3. Search Console opportunity rules

### 3.1 Fast-win review: high impressions / low CTR

For each query-page pair:
- Compare CTR against Avenize's own CTR at similar average positions, device, country and search type where sample size permits.
- Compare the last 28 days with the preceding 28 days, and the last 3 months with the previous 3 months.
- Review title, description, visible page promise, canonical, indexability and SERP intent before changing copy.
- Prioritize when impressions are material, CTR is below a position-matched internal baseline, the page is indexable, and the page can satisfy the query.
- Do not apply a universal CTR threshold across all positions or markets.
- Record the before-state and change date so the next measurement can test whether CTR and clicks improved.

### 3.2 Striking-distance queries

Use GSC queries with average position 5–20 and at least 50 impressions as a discovery filter, not a ranking guarantee. Check whether the correct existing page ranks, the intent, SERP fit, opportunities for better internal links/content/title clarity, and whether multiple Avenize URLs compete.

### 3.3 Non-brand acquisition

Use Google's branded/non-branded classification when the property supports it. Cross-check query results by excluding known brand spellings and product-name variants only where Google's classification is unavailable. Report non-brand clicks/impressions, share of total, leading clusters, landing pages, market and device. Do not treat zero rows as proof of zero demand until property, date window, permissions, filters and freshness are checked.

### 3.4 Time windows and markets

Default review windows: 28 days for recent movement, 3 months for stable patterns, and 12–16 months for seasonality where data exists. Segment by country and device. Avenize is intended for a global audience; do not assume the OpenSEO project's default US market represents all markets. Analyse Nigeria and other target markets separately where reliable data exists.

## 4. Seven discovery engines

| Engine | What to discover | Evidence | Output |
|---|---|---|---|
| Question intelligence | Recurring problems and questions | GSC queries, PAA observations, customer language, dated sources | Answer-led briefs and FAQ opportunities |
| AI-prompt intelligence | How people ask AI to solve, compare or recommend | Exact prompt, engine, date, answer mentions/citations, cited domains | Prompt clusters and source-gap actions |
| Comparison intelligence | Products/categories being evaluated | Comparison queries, SERP page types, competing URLs, intent | Fair comparison/alternative briefs |
| Purchase-intent intelligence | Searches showing evaluation or buying readiness | Pricing, cost, plans, demo, provider, software, alternative modifiers and SERP intent | Conversion-page opportunities |
| Non-brand demand | Searches introducing Avenize to new audiences | GSC non-brand query/page/country/device rows | Non-brand growth map |
| Search-performance intelligence | Existing visibility underperforming | GSC query/page CTR, impressions, clicks, position and trend | P0 title/snippet/content fixes |
| Competitor and trend intelligence | Growing demand and competitor weaknesses | Dated SERP observations, competitor URLs, trend series and source quality | Early content opportunities |

For each AI prompt preserve exact text, topic, searcher problem, market, engine, observation date, Avenize mention/citation, competitor mentions, cited domains/source types and recommended action. Track a balanced set of neutral prompts across discovery, evaluation and purchase intent. Never describe prompt-set counts as actual AI usage.

## 5. Original keyword clusters and topic universe

Original keyword clusters:
- Best CRM software
- CRM software for small businesses
- All-in-one business management software
- CRM automation software
- CRM with AI
- CRM vs ERP
- Business operating system
- CRM alternatives

Expand with modifiers only when supported by real SERPs/data: best, top, alternative, vs, compare, pricing, price, cost, plans, software, platform, for small business, agencies, consultants, professional services, retail and construction. Do not create one page per modifier; cluster by actual SERP intent.

The original ten educational topics remain the seed universe, not automatic product promises:

| Original topic | Educational angle | Candidate destination | Capability proof gate |
|---|---|---|---|
| Business valuation | Understand and improve business value | Business Value / Finance resource, if verified | No valuation-engine claim without proof |
| Manage cash flow | Cash-flow planning, visibility and control | Finance page and cash-flow education | Verify finance workflows/reporting |
| Improve profitability | Margins, cost visibility and performance | Finance / performance education | Verify metrics, calculations and data sources |
| Attract and retain customers | CRM, customer relationships and retention | CRM page and CRM education | Verify CRM workflows; no predictive AI claim without proof |
| Manage employees | People management, accountability and performance | People page | Verify HR/performance workflows and entitlements |
| Automate operations | Workflow and task automation | Automations page | Verify triggers, actions and plan availability |
| Prepare for investors | Investor readiness, records and reporting | Educational guide | No certification or fundraising-service claim |
| Manage inventory | Inventory visibility, stock and procurement | Inventory page | Verify current inventory scope and limits |
| Understand business performance | KPIs, reporting and decisions | Finance / BI education | Verify dashboards, metric definitions and freshness |
| Manage projects | Project planning, delivery and resources | Projects page | Verify current project/resource workflows |

## 6. Opportunity register schema

Every candidate row must preserve:
- Opportunity ID; discovery engine; exact query/prompt; topic cluster.
- Market/country; language; device; observation date; source and source URL/export.
- Search intent and buyer stage.
- GSC clicks, impressions, CTR and average position, when available.
- Trend direction and period, only when supported by dated trend data.
- SERP features and competing URLs/domains, when observed.
- Existing target URL or proposed URL; action: improve, create, consolidate, monitor or reject.
- Product-fit status: verified current, partial/limited, roadmap or educational-only; supporting code/test/evidence reference.
- Conversion path and measurable event, only if validated.
- Priority, owner, status, next action, last reviewed date and outcome after change.

### Priority definitions

- **P0 — Existing visibility quick win:** high impressions and position-adjusted low CTR, relevant indexable page, credible snippet/content fix.
- **P1 — Buying intent:** comparison, alternative, pricing or provider intent with truthful product fit and viable SERP opportunity.
- **P2 — Striking distance:** meaningful impressions and position 5–20; right page and intent can plausibly improve.
- **P3 — Question/AI discovery:** relevant recurring questions or AI prompts with a clear content/source gap.
- **P4 — Emerging/competitor gap:** dated evidence of growth or competitor weakness, but demand or fit needs validation.
- **Monitor/reject:** weak product fit, unsupported capability, negligible evidence, cannibalization or SERP intent mismatch.

A numeric score may be a tie-breaker only after hard gates. High estimated volume cannot override product truth, intent mismatch or poor SERP opportunity.

## 7. Existing repository integration

Use PR #1178's existing public-page architecture; map opportunities to existing URLs before creating pages:
- Comparison/alternative pages: public/compare/*/index.html and public/alternatives/*/index.html.
- Feature pages: public/features/*/index.html.
- Answer pages: public/answers/*/index.html.
- Resources: public/resources/*/index.html.
- Home/pricing/security: public/marketing/index.html, public/pricing/index.html, public/security/index.html.
- Route metadata: src/components/RouteMeta.tsx.
- Sitemap/crawler policy: public/sitemap.xml and public/robots.txt.
- Discovery assertions/rendered smoke: scripts/verify_discovery_contract.py, scripts/marketing-smoke.mjs and .github/workflows/launch-performance.yml.
- Page contract and implementation state: docs/seo/AVENIZE_PUBLIC_PAGE_PURPOSE_AND_CONTENT_ARCHITECTURE.md and docs/seo/AVENIZE_SEO_IMPLEMENTATION_REGISTER_2026-12-29.md.

Do not add a competing content architecture. Update the existing inventory and register as opportunities are validated.

## 8. Initial evidence snapshot — 29 December 2026

- OpenSEO project: Avenize / avenize.com. Search Console is connected to sc-domain:avenize.com. Google Analytics is connected to the Avenize Marketing property.
- Fresh Search Console reads for the last 3 months returned **zero rows** for (a) query + page pairs with at least 50 impressions, (b) non-brand queries, and (c) pages. This confirms no rows were returned for these requests; it does not establish why or prove there is no search demand.
- AI visibility tracker is not configured: no topics, prompts, engines or runs are saved. No prompt collection was started.
- Latest saved site-audit baseline reports 61 issues in its prior crawl: 36 thin-content warnings, 15 short descriptions, 3 multiple-H1 warnings, 1 missing-H1 warning, 3 long titles, 2 heading-order skips and a crawl-page-limit warning. This predates latest branch edits and is diagnostic only, not proof the warnings remain on the branch or live site.
- No paid keyword, SERP, prompt-research or competitor-research credits were spent.

### Empty Search Console diagnostic sequence

1. Confirm selected property and connected account permission.
2. Re-run 28 days, 3 months and 16 months without restrictive filters.
3. Check query, page, country and date dimensions independently.
4. Check branded classification only where supported by property traffic.
5. Compare date range/timezone with Search Console UI.
6. If still empty, capture the exact response and resolve property/access/data availability before reporting P0 opportunities.

## 9. Operating cadence

- Weekly: GSC quick wins, non-brand performance, striking-distance queries, query/page cannibalization and validated conversion events.
- Fortnightly: question clusters, comparison/buying-intent SERPs and competitor content changes.
- Monthly: AI prompt observations, trend review, topic coverage and content consolidation.
- After every page change: preserve before-state; recheck performance after sufficient data accumulates; record outcomes rather than assuming the edit worked.

## 10. Guardrails

- No paid OpenSEO credits without explicit user approval.
- No production deployment, domain/DNS changes, sitemap release or PR merge as part of this research-system implementation.
- No invented metrics, fake customer stories, unsupported AI/CRM/finance/HR/inventory/project capabilities, or competitor feature assertions without primary evidence.
- No mass creation of thin pages or one-page-per-keyword content.
- No broad keyword-tag replacement or AI prompt collection setup without explicit approval.
- PR #1178 remains draft until code/build/browser/independent verification and release gates are satisfied.

## 11. Ordered implementation register

| Priority | Item | State | Closure evidence |
|---|---|---|---|
| P0 | Establish method, evidence schema, priority definitions and repo mapping | IMPLEMENTED IN THIS WORKFILE | This document checked against original user strategy and page architecture |
| P0 | Resolve empty Search Console result set and identify actual high-impression/low-CTR opportunities | BLOCKED — zero rows in 3-month query/page, non-brand and page reads | Successful unfiltered GSC rows reconciled to Search Console UI |
| P1 | Build first P0 CTR and P2 striking-distance opportunity register | NOT STARTED — depends on GSC rows | Query/page evidence, baseline, recommended edit and measured follow-up |
| P1 | Map original 8 keyword clusters and 10 educational topics to existing URLs; identify cannibalization | PARTIALLY SPECIFIED — seed mapping above; SERP/volume validation not run | Intent-validated cluster-to-URL map; no duplicate pages |
| P2 | Question and AI-prompt discovery | NOT STARTED — AI tracker not configured; external prompt discovery is credit-gated | Exact dated prompts/questions, source/citation evidence and product-fit review |
| P2 | Comparison and purchase-intent SERP validation | NOT STARTED — credit-gated if OpenSEO SERP data is used | Dated SERP observations and buyer-intent briefs |
| P3 | Competitor and trend monitoring | NOT STARTED — trend/keyword datasets are credit-gated | Dated evidence series, competitor URLs and opportunity decisions |
| P3 | Recurring analytics/conversion measurement | NOT STARTED | Verified event definitions, test events and landing-to-signup conversion evidence |

**Closure rule:** implemented methodology ≠ populated opportunity register ≠ verified performance improvement ≠ released content. Each stage requires its own evidence.

## 12. GA4 organic acquisition and measurement baseline — 29 December 2026

The selected GA4 property is Avenize Marketing (properties/566269136), timezone Africa/Lagos. The Marketing web stream is enabled for https://avenize.com/ and enhanced measurement is enabled (scrolls, outbound clicks, site search, video engagement, file downloads, page changes and form interactions). Three key events are configured: close_convert_lead, qualify_lead and purchase. The measurement-health read returned zero configuration issues.

For 1–28 December 2026:
- Organic Search overview returned no sessions/users/key events; organic landing-page and organic page-performance reports returned zero rows.- Channel-group acquisition returned 60 Direct sessions (28 engaged), 5 Paid Search sessions (0 engaged) and 1 AI Assistant session (1 engaged). No Organic Search row was returned.- The key-event report returned zero rows for all channels. Three key events being configured is not evidence that any of them has fired or that conversion tracking is verified.- No organic search traffic or conversions are established by this GA4 window. The one AI Assistant referral session is an observed referral classification, not evidence of AI answer citations or prompt frequency.

**Interpretation:** Search Console and GA4 independently returned no organic search query/page or landing-page rows. Before diagnosing this as a traffic problem, verify the exact GA4/Search Console property tags and stream on the live public homepage, compare the UI reports, and test the three key events through a controlled non-customer test path. Do not generate synthetic customer events or alter production data to create apparent conversions.

## 13. Marketing measurement source inspection — 29 December 2026

Source inspection on the SEO branch found a likely instrumentation mismatch that must be resolved before trusting the organic acquisition baseline:

- The GA4 Admin API reports the selected Avenize Marketing web stream measurement ID as G-2P8RL1T60E.
- The app shell index.html loads public/boot.js. That bootstrap and src/lib/ga4.ts hard-code a different GA4 measurement ID, G-Y3Z19CEEP8.
- The React CookieConsent component loads GTM container GTM-P5V9QWQX only after analytics consent is granted. The GTM container's internal tag configuration has not been inspected, so its relationship to the selected Avenize Marketing property is unknown.
- The public marketing homepage at public/marketing/index.html contains no Google tag, GTM container, boot.js or CookieConsent script. It is a separate static HTML entrypoint served at the public root. Therefore the marketing landing page currently has no visible source-level analytics/consent bootstrap in this branch. Do not assume app-host analytics automatically covers the static marketing page.

**P0 instrumentation reconciliation:** verify the GTM container's destination property; choose one canonical GA4 measurement path; align the app bootstrap and ga4 event module to the selected property; implement a consent-respecting analytics bootstrap for the static marketing entrypoint and all indexable static SEO pages; then add regression checks for property ID, consent gating and page coverage. Do not inject a second tag or send analytics before consent. Keep Cookie Policy wording aligned with the actual implementation. This is a verified source mismatch/coverage gap, not yet a confirmed live-production defect; the current branch is not deployed and the live GTM container configuration is unknown.

## 14. Original keyword cluster → page map (proposed pending SERP validation)

This is an intent-first mapping to prevent multiple Avenize pages competing for the same query. These are proposed targets, not evidence of search volume or current rankings. Validate the actual SERP and capability claims before publication or page creation.

| Original keyword cluster | Primary intent | Primary target | Supporting destinations | Decision / guardrail |
|---|---|---|---|---|
| Best CRM software | Commercial investigation / shortlist | Proposed flagship article: /blog/best-crm-software-2027 | /features/crm; /compare; /alternatives | Keep the article independent and fair; compare real products with dated sources; no unsupported Avenize winner claim |
| CRM software for small businesses | Commercial investigation / product fit | /features/crm | /answers/who-is-avenize-for; /pricing | Improve the existing CRM page; do not create a second generic small-business CRM page without distinct SERP intent |
| All-in-one business management software | Category discovery / education | /answers/business-operating-system | /marketing/; /features/crm; /features/finance; /features/projects | Define category clearly; separate educational explanation from current product capability |
| CRM automation software | Feature evaluation / commercial | /features/automations | /features/crm; /answers/business-operating-system | Keep automation as the feature destination; verify actual triggers/actions and entitlements before claiming CRM-specific automation |
| CRM with AI | Emerging feature / commercial investigation | No dedicated page approved yet | /features/crm; /features/automations | Educational-only until AI CRM capability is verified; do not imply predictive AI, AI lead scoring or AI automation without proof |
| CRM vs ERP | Informational / comparison | Proposed answer page: /answers/crm-vs-erp | /answers/business-operating-system; /features/crm; /features/finance | Distinct from /answers/avenize-vs-crm; explain category differences without claiming Avenize replaces a full ERP |
| Business operating system | Category discovery / educational | /answers/business-operating-system | /marketing/; feature pages | One primary answer page; homepage supports brand/category conversion rather than duplicating the guide |
| CRM alternatives | Commercial investigation / switching | /alternatives | Individual /alternatives/* pages; /compare | Hub owns generic alternatives intent; competitor pages own their named alternatives intent |

### Original ten educational topics → existing capability surfaces

| Topic | Primary existing surface | Additional page decision |
|---|---|---|
| Business valuation | No verified dedicated surface | Educational resource only if demand/SERP supports it; no valuation-tool claim |
| Manage cash flow | /features/finance | Add a cash-flow guide only if distinct informational intent is evidenced |
| Improve profitability | /features/finance | Educational guide may be justified; verify financial metrics and calculation logic |
| Attract and retain customers | /features/crm | CRM page plus question-led retention content; no predictive retention claim without proof |
| Manage employees | /features/people | Improve existing page; distinguish HR administration from performance-management claims |
| Automate operations | /features/automations | Improve existing page; validate trigger/action/plan coverage |
| Prepare for investors | No verified investor-readiness product surface | Educational guide only; no fundraising service or certification claim |
| Manage inventory | /features/inventory | Improve existing page; verify stock/procurement scope and limitations |
| Understand business performance | /features/finance | Link to existing reporting only after metric definitions and data sources are checked |
| Manage projects | /features/projects | Improve existing page; verify resource-planning claims before adding them |

**No new SEO URLs are approved by this map alone.** New pages require a distinct search intent, observed SERP evidence, a real content gap and an Avenize-relevant next action.

## 15. No-cost SERP and buyer-question observations — 29 December 2026

These are public search-result observations, not keyword-volume or trend metrics. They seed content briefs and must be validated against GSC/Google Trends or an authorized keyword dataset before ranking by demand.

### Best CRM / small-business CRM SERP

- Recent 2027 list pages are already appearing in the results, including Findstack's 12-platform comparison and TechCurato's budget/team-size guide. The visible pattern is listicle + use-case shortlist + pricing table + methodology + dated official-source checks.
- Implication for the proposed Avenize flagship: a generic “10 platforms compared” list is not differentiated by itself. The article must show transparent evaluation criteria, total cost of ownership, tier restrictions, implementation/migration, usability/adoption, data ownership/export, security and a fair fit assessment. Clearly label research method and update date; disclose affiliate relationships if any; do not claim hands-on tests that were not performed.
- SERP examples: [Findstack — 12 Best CRM Software and Platforms for 2027](https://findstack.com/resources/best-crm-software); [TechCurato — Best CRM for Small Business in 2027](https://techcurato.com/best/crm-for-small-business/); [Fit Small Business — Best Sales Management Software in 2026](https://fitsmallbusiness.com/sales-management-software/).

### Observed buyer questions worth turning into content/FAQs

1. What business problem should the CRM solve first?
2. Which features are actually included in the plan tier we would buy?
3. What is the total cost after seats, setup, migration, training, add-ons and support?
4. Is pricing per user, seat, contact or workspace, and what happens when the team doubles?
5. Can we export contacts, custom fields, activities, files and history if we leave?
6. Which integrations are native, middleware-based or custom, and who maintains them?
7. Where is customer data stored, who can access it, and what security evidence is available?
8. What are the limits and overage rules for AI and automation usage?
9. How long will onboarding and data migration take, and what support is included?
10. Will employees actually use the system in their daily workflows?

These questions recur across [Capterra's small-business CRM selection guide](https://www.capterra.com/resources/how-to-choose-a-crm-for-your-small-business/), [Salesforce's CRM checklist](https://www.salesforce.com/crm/checklist/), [HubSpot's CRM buyer guide](https://blog.hubspot.com/sales/crm-buying-guide), and a recent [small-business CRM buying guide](https://guardenerai.com/downloads/crm-buying-guide-2026.pdf). They are observed content themes, not proof of exact query frequency.

### Comparison and category questions

- “What is the difference between CRM and ERP?” is a distinct educational intent; use primary category references such as [SAP's ERP vs CRM guide](https://www.sap.com/africa/resources/erp-vs-crm) and [Oracle's CRM vs ERP explainer](https://www.oracle.com/africa/erp/erp-vs-crm/). This supports a separate proposed /answers/crm-vs-erp page, not the existing Avenize-vs-CRM answer.
- CRM buying pages commonly compare workflow fit, user adoption, pricing model, migration, integrations, reporting, permissions and data portability. These can form the evaluation rubric for the flagship article and alternatives hub.
- “AI and automation limits” are visible in current buyer-guide questions and competitor feature positioning. Treat this as an emerging topic to monitor, not a proven rising trend until a dated Google Trends/keyword trend series confirms growth.

### Purchase-intent patterns to test

Use these observed modifiers as SERP/query filters: best, pricing, price, cost, plans, free, alternatives, vs, compare, for small business, for agencies, and for professional services. Search intent must be confirmed per result page; do not automatically generate a separate page for each modifier.

### Regional note

Avenize's global strategy remains primary. Keep Nigeria as a separately measured market, not a proxy for global demand. Local business-management platforms surfaced in broad searches, but no market-share or search-volume conclusion is drawn from these examples.
