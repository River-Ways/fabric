# Avenize B2B Visibility, Discovery, Marketplace and Growth Priorities

**Status:** Product architecture baseline — implementation planning committed; runtime implementation not yet certified.  
**Repository:** `River-Ways/fabric`  
**Branch:** `feat/b2b-visibility-discovery-priorities-20261213`  
**Date:** 2026-12-13

## 1. Correct product definition

The advertising requirement in this plan is **business-to-business (B2B) visibility and promotion**. Businesses use Avenize to explain what they do, showcase products and services, demonstrate capabilities, reach other businesses that may need them, and generate relevant enquiries, quote requests, bookings, orders, partnerships and repeat relationships.

This is not primarily a consumer-advertising network and is not a proposal to monetise arbitrary workspace screens with display ads. It is not a Google AdSense clone. External publisher monetisation, consumer ad exchanges and unrelated display inventory are outside this requirement unless separately approved later.

The product capability is named **Avenize Business Visibility & Discovery Network**. It connects four capabilities:

1. **Business showcase:** public, owner-controlled business identity, products, services, capabilities, evidence and contact paths.
2. **B2B discovery:** businesses find other businesses, suppliers, service providers, specialists, distributors, partners and opportunities.
3. **Business promotion:** paid and organic ways for a business to increase relevant visibility and receive qualified commercial enquiries.
4. **Marketplace transactions:** where supported, move from discovery to enquiry, quotation, booking, order, contract, payment, fulfilment and after-sales relationship.

Avenize owns the business context, discovery experience, promotion controls and outcome measurement. External platforms such as Meta, X and LinkedIn remain separate distribution channels with their own APIs, policies, targeting constraints and delivery algorithms.

## 2. Product principles and non-goals

- B2B relevance and commercial usefulness outrank raw impressions, clicks or reach.
- Every business can have an accurate, useful showcase; paid promotion must never be required for basic discoverability.
- Public showcase content is explicitly selected and approved by the business. Internal CRM, finance, payroll, customer, employee, project and other workspace records remain private by default.
- No inferred sensitive traits, covert profiling, scraping of private platform data, or bypassing external platform policies.
- Paid placement is clearly labelled; organic ranking and paid ranking are distinguishable.
- No guarantee of leads, sales, rankings or return on spend.
- No transaction fees, publisher payouts or payment claims until payment, refunds, disputes, reconciliation and ledger controls are verified.
- The same canonical business identity and service/product records should power the showcase, marketplace, CRM, procurement, sales, finance and reporting. Avoid duplicate catalogs and duplicate identities.
- The experience must work globally: localisation, country/currency, geography served, languages, time zones, business verification appropriate to market and regional policy.
- Avenize must not expose ads inside confidential or sensitive work contexts (payroll, employee appraisal, private financial records, customer conversations, etc.).

## 3. The B2B business showcase

### 3.1 Public business profile

A business owner can explicitly publish:
- Business name, logo, public description and verified contact channels.
- Industry, sub-industry, business type and business model.
- Products and services, packages, capabilities and specialisations.
- Problems solved, customer/business types served and industries served.
- Service geography: local, regional, national, cross-border or remote.
- Operating hours, service availability and lead-time where relevant.
- Credentials, licences, certifications, case studies, portfolio and evidence, with approval and expiry/review controls.
- Public price indications or quote-based pricing preference.
- Languages, accessibility and delivery/service constraints.
- Public website, booking, catalogue and approved social links.
- Calls to action: enquire, request quote, book consultation, request catalogue, become a distributor, partner or buy.

Every field needs a visibility setting and preview before publication. Private fields must never become public through default selection, broad database reads or accidental AI-generated copy.

### 3.2 Offer and capability records

Support different commercial objects without forcing all businesses into a product-only catalog:
- Physical products and stock.
- Digital products and software.
- Professional and managed services.
- Projects, contracts and custom engagements.
- Wholesale, distribution, reseller and franchise opportunities.
- Training, events and certifications.
- Equipment hire, logistics and other industry-specific offerings.

Each object should have owner, business, category, description, media, availability, geography, pricing mode, terms, evidence, status, version, publication approval and contact/conversion action. Industry extensions must be additive to a shared core model.

## 4. B2B discovery and matching

Search and discovery should understand commercial need, not just keyword similarity.

### Search dimensions
- What the buyer needs: product, service, expertise, capacity, supplier, partner or opportunity.
- Industry/sub-industry and business context.
- Location and service coverage.
- Business type and customer segments served.
- Capability, certification, experience and evidence.
- Availability, delivery terms and price/quote preference.
- Verified status, reputation and quality signals.
- Language and communication preference.

### Discovery experiences
- Search and browse directory.
- Industry and location directories.
- Categories, subcategories and specialist niches.
- Similar/alternative providers.
- Recommended suppliers and professional services.
- New/verified/available provider discovery.
- Buyer-posted needs and requests for quotation (RFQ).
- Saved providers, comparison and shortlist.
- Introductions, enquiries and controlled messaging.
- Partner, reseller, distributor and collaboration discovery.
- Personalised recommendations with an explanation of why a result is relevant.

### Matching and ranking safeguards
- Explain important ranking factors in plain language.
- Separate organic relevance from sponsored placement.
- Do not let payment override safety, eligibility, relevance or a buyer's explicit filters.
- Do not invent ratings, reviews, credentials, availability or performance.
- Reviews must be tied to authentic eligible interactions and moderated for abuse.
- Provide reporting, appeal and correction mechanisms.
- Avoid discriminatory or sensitive-attribute targeting.

## 5. Business promotion and campaign model

A business can promote a showcase, product, service, offer, event, capability or specific lead-generation action.

### Campaign objectives
1. Increase qualified business visibility.
2. Generate relevant business enquiries.
3. Generate quote/RFQ requests.
4. Book consultations, demonstrations or appointments.
5. Generate catalogue/product requests.
6. Recruit distributors, resellers, suppliers or partners.
7. Drive marketplace product/service orders.
8. Promote events, training or business opportunities.
9. Retain and re-engage existing business customers where lawful and consented.

### Promotion controls
- Target industries and sub-industries.
- Target business types, sizes and maturity bands where legitimately supplied/available.
- Target geography and service area.
- Target stated business needs, categories and contextual intent.
- Select the offer, CTA, campaign objective, duration and budget.
- Set frequency limits and exclusions.
- Choose organic, sponsored or external distribution.
- Review a preview and estimated eligible audience where supportable.
- Approve creative, claims, terms and destination before publication.
- Pause, edit, end and audit campaigns.
- Report spend, delivery, enquiries, qualified opportunities, orders and attributed revenue with confidence/limitations.

Avenize should support both organic business visibility and paid promotion. Paid promotion may buy additional eligible exposure, not guaranteed commercial outcomes or unrestricted top placement.

## 6. Audience intelligence — B2B, not generic consumer profiling

The Avenize Audience Intelligence layer should construct audience strategies from:
- Buyer organisation context and declared business profile.
- Industry, sub-industry and business model.
- Products/services and category needs.
- Stated requirements, RFQs, search intent and contextual activity.
- Geography and ability to serve.
- Buying roles and professional context only where permitted and platform-supported.
- Prior first-party commercial relationships and consented interaction signals.
- Outcomes such as qualified enquiries, quotes, orders and repeat business.

Do not infer or target sensitive personal characteristics. Do not assume an individual employee's activity is the organisation's purchasing intent. Keep account-level business intent distinct from individual-level personal data.

### Platform adapters
- **Meta:** adapt the campaign strategy to permitted Meta objectives, audience controls, customer-provided audiences, conversion signals and supported expansion features.
- **X:** adapt to supported keywords, topics/interests, follower/context and engagement options where available.
- **LinkedIn:** adapt to supported company, industry, job-function, seniority and professional audience controls where available.
- **Avenize native discovery:** match businesses using Avenize's own published business/offer records, declared needs and eligible contextual signals.

The common strategy is portable; platform audience definitions, data permissions, match rates, exclusions and campaign delivery are not assumed to be portable or identical. Keep platform API versions, access scopes, policy requirements and capability gaps in adapter contracts.

## 7. Marketplace lifecycle

Marketplace is the transaction-capable extension of B2B discovery, not a separate duplicate product.

Required lifecycle:
1. Seller/provider registration and business verification.
2. Public profile and offer/catalogue creation.
3. Review, moderation and publication.
4. Buyer discovery and shortlist.
5. Enquiry, introduction or RFQ.
6. Provider response, clarification and quote.
7. Negotiation, booking, purchase order or contract.
8. Payment initiation and independently verified payment status.
9. Fulfilment, delivery or service execution.
10. Acceptance, invoicing, refund, dispute and support.
11. Review and repeat purchase.
12. Supplier/customer relationship synchronisation into the buyer/seller's own CRM, Procurement, Sales, Finance and Operations workspaces with tenant isolation.

Support product sellers, service providers, professional firms, manufacturers, wholesalers, distributors, contractors and industry-specific suppliers. Include B2B commercial terms such as MOQ, volume pricing, tiers, lead times, credit terms where supported, delivery regions, recurring services, framework agreements and quote validity.

## 8. Monetisation model

Potential models, enabled only when the corresponding controls are verified:
- Paid featured business profile.
- Sponsored category/search placement.
- Sponsored showcase, offer or product.
- CPC for eligible measurable clicks.
- Qualified-lead pricing only with a precise valid-lead definition, dispute process and duplicate/fraud controls.
- Subscription tiers for advanced business visibility and analytics.
- Marketplace transaction commission after payment/refund/dispute/reconciliation certification.
- Event, industry directory or category sponsorship.

Keep basic profile creation and organic discovery available under a fair baseline. Publish clear pricing, placement rules, billing records, invoices, campaign spend limits, refunds/credits and reporting. Do not seed or activate unapproved prices in code. The existing commercial price book remains authoritative; transaction fee schedules stay inactive until payment lifecycle verification.

## 9. Onboarding priorities

Onboarding remains the immediate customer-readiness priority. Do not delay Customer One to build the full marketplace.

### P0 — Customer One safe onboarding
- Verify the actual current signup, email verification, password recovery, invited-user and owner flows.
- Complete business creation using the canonical server-side path.
- Capture only information needed to operate the workspace.
- Confirm industry/sub-industry and business type without treating them as permissions.
- Select tools/modules and adaptive navigation without hiding authorised features.
- Complete role/permission and invitation handoff.
- Verify welcome/security/invitation emails, delivery state and retry/error handling.
- Ensure a real first useful action and a clear next step.
- Verify tenant isolation, privacy and no fake/demo customer records.
- Record activation evidence and recoverable errors.

### P1 — Growth-ready business identity (after the critical Customer One path)
- Add optional business discovery intent: find customers, find suppliers/providers, find partners, or manage operations only.
- Capture business category, subcategory, specialisations and business model.
- Capture products/services/capabilities and problems solved.
- Capture customer business types/industries served.
- Capture service geography, remote/cross-border coverage and languages.
- Capture public contact/CTA preference.
- Offer public showcase setup as an explicit opt-in, with private draft by default.
- Let the owner choose each public field and preview the exact public profile.
- Allow invited employees to contribute only within granted permissions; owner/admin approval controls publication.
- Provide skip/defer and return-later paths; never block workspace activation on public marketing setup.

### P2 — Activation and ongoing quality
- Profile completeness and accuracy prompts.
- Verified contact/business credentials where available.
- Offer/catalogue setup and availability.
- Enquiry response workflow and SLA reminders.
- CRM lead creation and source attribution.
- Guided discovery of relevant suppliers/providers.
- Profile freshness, review/credential expiry and owner notifications.
- Analytics on discovery and qualified enquiries with privacy-safe aggregation.

## 10. Ads Gate — define the gate correctly

The existing repository's **Ads Readiness Gate** is Avenize's own paid-acquisition/release certification gate. It is not the same as the customer-facing B2B promotion product and must not be renamed or used to block basic business showcase creation.

### Pre-Ads Gate priorities (P0)
- Customer One onboarding and critical business workflows safe.
- Production host and Cloudflare route verification.
- Authentication, tenant isolation, permissions, privacy and security certification.
- Public marketing/signup/onboarding funnel instrumentation.
- Consent management and proof that non-essential analytics/ad tags do not fire before consent where consent is required.
- Meta Pixel/GA4 (or approved analytics) configuration and CSP/network evidence.
- UTM/referrer attribution across landing → signup → business creation → activation → checkout.
- Paystack checkout, provider verification, webhook, ledger, entitlement and email lifecycle evidence.
- One controlled, verified payment and one deduplicated attributed purchase/revenue event before paid acquisition claims.
- CI, build, security, browser and production smoke evidence.
- Clear campaign landing page, truthful product claims, support/contact path and privacy disclosures.
- No production release solely because a source PR is open or a local check passes.

### Ads Gate evidence rules
- Separate source-present, test-passed, independently-verified, deployed and production-verified statuses.
- Payment is never marked successful based on browser redirect alone.
- Analytics is best-effort and must not block signup, onboarding, payment or workspace use.
- No external paid acquisition until the current gate returns a supported GO and required live evidence is attached.
- The gate does not certify the customer-facing Ads Studio, B2B discovery or marketplace.

### Post-Ads Gate priorities
- Start Avenize's own paid acquisition only after GO and owner approval.
- Use the same B2B positioning and proof-led business showcase.
- Measure qualified business signups, activated workspaces, retained businesses and revenue, not vanity traffic.
- Operate the B2B showcase and discovery MVP in controlled release; collect feedback and correct poor matches.
- Introduce sponsored placements only after organic relevance, moderation, ranking transparency and reporting are proven.
- Expand Meta/X/LinkedIn campaign integrations when API access, app review, permissions and policy requirements are satisfied.
- Expand marketplace transactions only after checkout, ledger, refunds, disputes, fulfilment and reconciliation are certified.
- Add external publisher inventory/AdSense-style monetisation only as a separate future proposal; it is not part of the current requirement.

## 11. Cross-module integration requirements

- **Onboarding:** business identity, industry, service geography, visibility preferences.
- **CRM:** enquiries, leads, accounts, activities, follow-up, qualification and conversion.
- **Sales:** quotes, proposals, pipeline, orders and revenue.
- **Procurement/Vendors:** buyer requests, supplier discovery, RFQs, supplier evaluation and purchase orders.
- **Finance/Accounting:** invoices, verified payments, commissions, refunds, reconciliation and profitability.
- **Inventory/Operations:** stock availability, fulfilment, delivery and service capacity.
- **Projects/Tasks:** service delivery and commercial commitments.
- **Knowledge/Files:** approved brochures, catalogues, certifications and case studies.
- **Marketing/Campaigns:** creative, campaigns, distribution and attribution.
- **Business Brain/BI:** lead quality, conversion, customer value, CAC, margin and recommendations.
- **Partner ecosystem:** consultant/agency referral, multi-client workspace, consented handoff and commission ledger.

All cross-module writes must use canonical records and server-side authorization. Never duplicate customer or supplier identities unnecessarily.

## 12. Trust, safety, privacy and quality

- Tenant-scoped data access and RLS for all private records.
- Separate public published fields from private workspace data.
- Explicit publication consent, preview, withdrawal and takedown.
- Business verification levels with evidence, expiry and dispute process.
- Provider moderation, prohibited/restricted goods/services policy, fraud and impersonation controls.
- Report, block, dispute, correction and appeal workflows.
- Sponsored labels, placement disclosure and organic ranking explanation.
- Anti-spam, enquiry rate limits, duplicate/fake lead detection and bot protection.
- Review authenticity and moderation.
- No sensitive personal targeting or unauthorised contact-list uploads.
- Data minimisation, retention, deletion, export and consent withdrawal.
- Accessible mobile-first UX, low-bandwidth support and clear empty/error states.
- Localisation, currencies and cross-border legal/tax configuration.

## 13. Implementation sequence and gates

| Priority | Delivery | Entry/exit rule |
|---|---|---|
| P0 | Repository and existing implementation reconciliation | Confirm current main, open PR dependencies, feature flags, schema and actual deployed state. |
| P0 | Customer One onboarding and production defects | Canonical signup/invite/business creation, tenant-safe first-use journey, real evidence. |
| P0 | Existing Ads Readiness Gate closeout | Fix source defects; execute CI/security/browser/live/payment/attribution evidence; no GO by assumption. |
| P1 | B2B showcase data contract and privacy boundary | Canonical profile/offer model, explicit publish consent, RLS and tests before public exposure. |
| P1 | Business showcase MVP | Owner-managed public profile, preview, publish/unpublish, contact CTA and public/private boundary tests. |
| P1 | B2B directory and discovery MVP | Search by category, need, industry and geography; organic ranking and relevance explanation. |
| P1 | Enquiry and RFQ lifecycle | Enquiry → CRM lead → provider response → quote/booking, tenant-safe and auditable. |
| P2 | Organic business growth tools | Shareable profile/catalogue, SEO metadata, referral attribution and analytics. |
| P2 | Sponsored promotion MVP | Campaign objective, budget cap, eligibility, sponsored label, placement, billing record, pause and outcome reporting. |
| P2 | Partner and agency workspace | Multi-client permissions, referrals, attribution, co-branding and revenue share controls. |
| P3 | Marketplace transaction lifecycle | Orders, payments, fulfilment, disputes, refunds and reconciliation. |
| P3 | External ad platform adapters | Meta, X and LinkedIn, only supported API capabilities and policy-compliant data transfer. |
| P3 | Advanced audience and business matching | Need-based recommendations, company/industry matching, quality feedback and experiments. |
| Later / separate approval | External publisher ad network | Separate business case, inventory standards, publisher contracts, fraud controls and payout certification. |

## 14. Required register IDs

| ID | Requirement | Initial status |
|---|---|---|
| AV-ONB-B2B-001 | Optional B2B discovery intent in onboarding | Not assessed |
| AV-ONB-B2B-002 | Industry, sub-industry, business model and capability capture | Not assessed |
| AV-ONB-B2B-003 | Explicit public/private field selection and preview | Not assessed |
| AV-BIZ-001 | Canonical public business showcase | Not assessed |
| AV-BIZ-002 | Offer, product, service and capability catalog | Not assessed |
| AV-DISC-001 | B2B directory and search | Not assessed |
| AV-DISC-002 | Need/industry/geography relevance matching | Not assessed |
| AV-DISC-003 | Organic/sponsored separation and ranking explanation | Not assessed |
| AV-LEAD-001 | Enquiry and contact lifecycle into CRM | Not assessed |
| AV-RFQ-001 | Request-for-quotation and provider response | Not assessed |
| AV-PROMO-001 | Business promotion campaign and budget controls | Not assessed |
| AV-PROMO-002 | Sponsored placement labels, eligibility and reporting | Not assessed |
| AV-AUD-001 | B2B audience strategy and permitted signal model | Not assessed |
| AV-EXT-001 | Meta adapter capability and policy contract | Not assessed |
| AV-EXT-002 | X adapter capability and policy contract | Not assessed |
| AV-EXT-003 | LinkedIn adapter capability and policy contract | Not assessed |
| AV-MKT-001 | Marketplace seller/provider onboarding and catalog | Not assessed |
| AV-MKT-002 | Quote/order/booking/contract lifecycle | Not assessed |
| AV-MKT-003 | Payment, refund, dispute and reconciliation certification | Not assessed |
| AV-TRUST-001 | Public/private tenant boundary and publication consent | Not assessed |
| AV-TRUST-002 | Provider verification, moderation, reporting and anti-fraud | Not assessed |
| AV-ATTR-001 | Enquiry-to-sale attribution and deduplication | Not assessed |
| AV-PART-001 | Consultant, agency and referral partner ecosystem | Not assessed |

Statuses are deliberately **Not assessed** until each requirement is reconciled against source, tests and production evidence. Existing marketplace pricing/entitlement infrastructure is not proof that the public B2B marketplace lifecycle exists.

## 15. Current repository observations (not certification)

Inspected the connected repository's default branch and these existing source artifacts:
- `docs/domains/ONBOARDING.md` describes the canonical onboarding state machine, business creation RPC, tool selection and invite flows.
- `src/pages/Onboarding.tsx` contains a six-step owner onboarding flow and selectable workspace tools.
- `docs/commercial/MARKETPLACE_MONETIZATION.md` says marketplace infrastructure is hidden, globally disabled by default and entitlement/feature-flag gated.
- `supabase/migrations/20261003134400_commercial_marketplace_pricing.sql` contains commercial product/price, entitlement and fee-schedule foundations; fee schedules default inactive.
- `src/lib/useMarketplaceCommercials.ts` checks marketplace access and price records.
- `src/pages/Vendors.tsx` and `src/pages/VendorPortal.tsx` are internal supplier/vendor management surfaces, not evidence of a public multi-tenant B2B discovery directory.
- `DISCOVERY_INTELLIGENCE_ARCHITECTURE.md` is about SEO/AEO/GEO and public brand discovery; it explicitly protects private workspace data. It is adjacent infrastructure, not a complete B2B marketplace.
- `docs/operations/ADS_READINESS.md` and `scripts/ads-readiness-gate.mjs` define Avenize's own paid-acquisition readiness evidence. They do not certify customer B2B promotion features.

These observations establish where to investigate and reuse; they do not establish current production deployment, successful tests or feature completeness.

## 16. Engineering execution contract

1. Reconcile open PRs and existing code before building duplicate functionality.
2. Implement in isolated branches; do not change production routes, secrets, live feature flags, payment configuration or production data without explicit approval.
3. Reuse canonical business, CRM, product/service, vendor, quote, order and payment entities where semantically correct.
4. Add migrations only after schema/RLS design and forward/rollback or safe-recovery plan are reviewed.
5. Tests must cover tenant isolation, public/private exposure, consent withdrawal, role permissions, search relevance, sponsored disclosure, budget enforcement, duplicate enquiries, fraud/rate limits and full conversion lifecycle.
6. Execute FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE.
7. Report exact commit, changed files, tests run and results. Never describe a plan or source commit as deployed/certified.
8. Consolidate related code and release once after certification; no repeated deployment for each small change.

## 17. Immediate next engineering slice

The first safe implementation slice is documentation and source reconciliation (this file). Next, inspect and map the current onboarding, feature flags, marketplace schema/RLS, CRM lead/quote records, public route policy and open Customer One/Ads Gate PRs into the IDs above. Then select the smallest code change that improves Customer One readiness without exposing public business data or enabling marketplace prematurely.

**No runtime code, database migration, production feature flag, payment, merge or deployment is changed by this planning document.**
