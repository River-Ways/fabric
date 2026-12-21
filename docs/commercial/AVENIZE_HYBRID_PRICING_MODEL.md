# Avenize Hybrid Pricing Model

Status: Canonical target architecture — implementation required
Version: 2.0
Effective direction: 2026-12-21
Scope: Commercial model, catalog, quotes, checkout, billing, entitlements and pricing UX

> This document supersedes the fixed-tier-first pricing formula in the prior pricing strategy and commercial constitution. Existing fixed subscriptions remain supported for backward compatibility until a separately verified migration and customer-transition policy is approved. This document does not authorize changing live prices, charging customers, enabling a provider, or applying a production migration.

## 1. Commercial formula

The recurring subscription price is:

**Monthly price = F + Σ Cᵢ + S + A**

Where:

- **F — Foundation:** the core Avenize operating platform.
- **Cᵢ — Capabilities:** the individually selected, sellable capabilities the business needs.
- **S — Business Scale:** the adjustment for the business's organizational and operational complexity.
- **A — Add-ons:** optional advanced services or capacity.

The model is business-led, not a feature-count or seat-count tariff. Business needs and complexity determine the commercial shape. Capacity and measured consumption support delivery, cost control and fair limits; they are secondary pricing inputs and must not become surprise charges.

A business must be able to understand what each selected component contributes to its quote.

## 2. Foundation

Foundation is the minimum paid Avenize platform layer. It provides the common operating environment and the baseline services required for selected capabilities to work together.

Foundation is not a disguised legacy Starter tier. Its included scope, limits and commercial rate must be explicitly catalogued and approved. A capability must not silently duplicate a Foundation entitlement.

## 3. Capabilities

Capabilities are independently selectable, catalogued business outcomes or operating domains. A capability may contain multiple modules and workflows; it is not necessarily one route, page, table or code module.

Each capability catalog entry must define:
- stable machine key and customer-facing name;
- plain-language outcome and scope;
- dependencies and incompatibilities;
- readiness/release status;
- entitlement keys and enforcement points;
- applicable scale/capacity dimensions;
- region/currency price entries and effective dates;
- whether it is selectable, included by Foundation, bundled, or retired.

Do not sell a capability merely because a route or feature flag exists. Commercial availability must require the capability to be released and its operational/security readiness gate to pass. Unknown or unreleased capabilities fail closed.

## 4. Business Scale

Business Scale represents the complexity of the operating organization, not simply the number of users. Its dimensions may include, where relevant:
- people and organizational structure;
- number of operating locations;
- number of businesses, legal entities or subsidiaries;
- governance, approvals and control requirements;
- workflow and operational breadth;
- reporting and oversight complexity.

The scale assessment must use understandable questions and business language. Avoid technical configuration jargon. A scale result and its price contribution must be explainable and visible before checkout.

Seats, storage, automation runs, AI operations, integrations, API requests and support capacity may define included limits or optional capacity add-ons. They must not silently substitute for the Business Scale assessment.

The catalog must support a documented scale rubric and deterministic mapping from customer answers to a scale band. Do not invent scale bands or prices in implementation; commercial owners must approve them.

## 5. Add-ons and capacity

Add-ons are optional, explicitly named services or additional capacity. Every add-on must specify:
- the customer benefit;
- whether it is recurring, one-time or usage-based;
- its unit and included allowance, if metered;
- the billing period and proration behavior;
- dependencies, readiness and entitlement effect;
- cancellation and renewal behavior;
- region/currency availability.

Potential capacity dimensions include seats, locations, storage, automation, AI, integrations, API, advanced support and additional entity capacity. These are examples for catalog design, not approved billable products or rates.

No metered charge may be introduced without a reliable server-side meter, idempotency, period boundaries, customer-visible explanation, limits/alerts and tests.

## 6. Regional price books

Maintain independent, approved price books for:
- Nigeria — NGN;
- International — USD.

USD prices are strategic commercial decisions, not automatic FX conversions from NGN. Do not derive, round or refresh USD rates from exchange rates.

Each catalog price entry must identify its currency, billing cadence, amount in minor units, effective-from/effective-to dates, publication state and catalog version. A quote must use one currency and one coherent published price-book version. Do not mix currencies in a single checkout.

Support monthly and annual billing. Annual discounts are explicit catalog policy, not an assumed percentage. The annual amount and effective discount must be shown before payment.

## 7. Authoritative data and quote integrity

Avenize's own commercial catalog and server-side pricing resolver are authoritative. Browser code may submit selected component keys and business answers; it must never supply authoritative amounts, discounts, tax, provider plan IDs or entitlement state.

The server must:
1. authenticate the caller and resolve active business membership;
2. validate that every selected item is published, released, compatible and available in the requested region;
3. resolve the applicable price-book version and billing cadence;
4. derive Business Scale from validated business answers;
5. calculate Foundation + capabilities + scale + add-ons using integer minor units;
6. apply approved discounts, taxes and fees according to explicit policy;
7. return a quote with a stable ID, expiry, currency, line items and total;
8. persist an immutable quote/checkout snapshot before provider initialization.

Recalculate and validate the quote server-side at checkout. Reject stale, expired, modified or mismatched quotes. The provider amount must exactly match the persisted quote total.

Invoices and payment transactions must preserve the quote's component-level price snapshot, currency, tax, discounts, catalog version, billing period and business association. Later catalog edits must never rewrite historical invoices or silently change an existing subscription's locked renewal amount.

## 8. Subscription and entitlement lifecycle

- New subscription activation: grant only the purchased and released capabilities after verified payment.
- Upgrade: add capabilities or scale only after confirmed payment; preserve existing access until the upgrade is paid.
- Downgrade: schedule for the next renewal; do not remove paid access early.
- Cancellation: preserve paid access through the end of the paid period, unless an explicit, lawful immediate-cancellation case applies.
- Failed payment: use a documented retry schedule and grace period; notify the customer and avoid accidental immediate data loss.
- Renewal: use the subscription's locked commercial snapshot or an explicitly accepted renewal quote. Never silently reprice.
- Reactivation: create/restore access only from a verified paid state and current compatible catalog selection.

Entitlements must be derived from the subscription's purchased component set, then intersected with capability readiness and the user's role/permissions. The existing legacy plan code may remain as a compatibility/package label during transition; it must not be the sole authority for new hybrid purchases.

## 9. Payment provider boundaries

Paystack remains the primary intended provider for NGN. USD collection and recurring behavior must be treated as unverified until the actual merchant configuration, supported currency, webhook verification, refund behavior and recurring authorization flow have been tested.

A hosted checkout/payment link is not the same as an automatic recurring charge. The system must distinguish:
- customer-initiated hosted checkout for a specific invoice or billing cycle;
- recurring collection using a verified reusable authorization or provider subscription mechanism.

Each business subscription invoice/billing cycle must have its own server-calculated amount and payment reference. Do not assume a permanent static link per capability is sufficient.

Provider webhooks are untrusted until signature/authenticity, amount, currency, reference, business, invoice and idempotency are verified server-side. Provider state is evidence of payment; Avenize's ledger and subscription state remain the application's authority.

## 10. Backward compatibility and migration

The existing five fixed plan codes (Starter, Team, Business, Pro, Scale), legacy feature JSON and existing subscription price snapshots must continue to work for current customers during migration.

Do not:
- rewrite historical migrations;
- delete or reinterpret legacy plan codes in place;
- overwrite existing customer prices;
- infer a new capability selection from a legacy plan without a reviewed mapping;
- grant new capabilities to existing subscribers by assumption.

Introduce the hybrid catalog alongside the legacy catalog. Provide explicit, tested mapping and a customer-safe transition path before any legacy plan is retired. Existing customers retain their contracted access and price unless they knowingly accept a change.

## 11. Required implementation layers

The implementation must align, as one coherent release:
1. commercial catalog and versioned regional price books;
2. capability, dependency, readiness and entitlement catalog;
3. business profile/scale assessment and deterministic scale resolver;
4. server-side quote/pricing engine;
5. pricing and selection UX with live, explainable quote breakdown;
6. quote persistence, checkout and immutable invoice snapshots;
7. payment provider/webhook reconciliation;
8. subscription lifecycle and component-level entitlements;
9. capacity metering, alerts and add-on enforcement where approved;
10. analytics, audit trail, customer communications and admin governance;
11. regression, security, tenant-isolation, replay and migration tests.

A partial UI calculator is not implementation. A payment checkout without component snapshots is not implementation. A paid subscription without matching server-enforced entitlements is not implementation.

## 12. Commercial approval and release gates

No commercial amount is approved by this architecture document. Do not invent Foundation, capability, scale, add-on, annual-discount, tax or grace-period values.

Before live pricing can be published, the commercial owner must approve:
- Foundation scope and rates;
- capability list, scope and each regional rate;
- scale rubric, bands and rate adjustments;
- add-on catalogue and rates;
- monthly/annual policy and annual discounts;
- NGN and USD price books independently;
- taxes, rounding, refund, proration and renewal policy;
- provider and recurring-collection behavior.

Before launch, independently verify quote arithmetic, immutable snapshots, tenant isolation, payment reconciliation, retries, upgrade/downgrade/cancellation timing, entitlement enforcement, historical customer protection and all applicable provider paths.

No production migration, deployment, live catalog activation, payment collection or customer repricing is authorized by this document.


## 13. Business-needs guidance and recommendations

Avenize must help a business discover what it needs instead of expecting the owner to understand software categories before choosing. A guided recommendation experience is part of the hybrid pricing journey and must be available across onboarding, public pricing discovery, the signed-in workspace and Sarah (the contextual assistant).

### 13.1 Understand the business first

With the owner's knowledge and permission, gather understandable information about:
- industry, business type and specialist niche;
- products or services provided and customers served;
- team structure, operating locations and legal/business entities;
- the way work currently moves from enquiry to delivery and payment;
- goals, recurring problems and operational bottlenecks;
- current tools and workflows the business wants to improve.

Ask only questions relevant to the next decision. Allow the owner to skip nonessential questions, correct assumptions and update answers later. Do not require technical knowledge or force a long questionnaire before the owner can explore Avenize.

### 13.2 Recommend outcomes, not a list of software

Map validated business context to released capabilities and their real outcomes. A recommendation must identify:
- the capability and the business problem it may solve;
- why it is relevant to this business, using the answer or signal that supports it;
- whether it is essential for the stated goal, recommended, optional or not currently needed;
- dependencies, prerequisites and readiness status;
- what the capability includes and any relevant limits;
- its exact price contribution in the selected regional price book, or clearly state that its price is not yet published;
- what changes in the complete monthly and annual quote if selected.

Recommendations must be industry-native and specific to the business's actual sub-industry and workflows where supported by reliable catalog knowledge. Do not recommend a capability merely because it exists, is profitable, or is technically available.

### 13.3 Evidence, confidence and explainability

Every recommendation must have a traceable reason, such as an owner answer, an explicitly connected business signal, or an approved industry/workflow rule. Distinguish facts supplied by the owner from inferences. Show uncertainty where evidence is weak; ask a short clarifying question or label the recommendation as tentative rather than presenting a guess as fact.

Use deterministic, versioned recommendation rules initially where possible. If AI is used to interpret context or explain a recommendation, constrain it to the published capability catalog, readiness state, approved rules and price-book data. AI must not invent capabilities, availability, prices, discounts, limits or guarantees. Record the recommendation-rule/catalog version and the reason codes used so results can be audited and tested.

### 13.4 Owner choice and commercial safeguards

Recommendations are advice, not purchases or mandatory requirements. The owner must be able to accept, reject, postpone or ask for an explanation. No recommendation may silently:
- add a paid capability or add-on;
- change Business Scale or the business's answers;
- increase a quote, create a checkout or initiate a payment;
- grant access or alter an existing subscription.

Only an explicit owner action may change selected items. Recalculate and display the complete price before checkout. Clearly distinguish included Foundation items, selected paid capabilities, scale adjustment and optional add-ons. If a capability is unavailable, unreleased or not ready, explain that it cannot currently be purchased; never present it as an active paid recommendation.

### 13.5 Learn as the business changes

Where the owner has granted appropriate access and the data is available, Avenize may use permitted usage and workflow signals to identify emerging needs and suggest a review. Explain which signal prompted the suggestion, avoid over-interpreting isolated activity, and let the owner control the use of connected data. Recommendations must respect tenant boundaries, role permissions, privacy settings, data minimization and retention rules.

Do not use sensitive business data for recommendations without a valid purpose and permission. Do not expose one business's information to another business, use private employee/customer content for unrelated commercial targeting, or sell recommendations as sponsored placement. Paid placement must never influence the assessment of what the business genuinely needs.

### 13.6 Required recommendation acceptance tests

The implementation must prove that:
- different industries and operating models receive meaningfully different, relevant recommendations;
- recommendations cite understandable reasons and distinguish supplied facts from inferred needs;
- unsupported or low-confidence recommendations are qualified or withheld;
- only published, released, ready and regionally sellable capabilities can be recommended for purchase;
- dependencies and incompatible selections are explained and enforced;
- accepting, rejecting or postponing a suggestion changes no subscription or payment state by itself;
- the quote changes only after explicit selection and always shows the full price impact;
- no model-generated price, capability, limit or entitlement can override the authoritative catalog;
- recommendations respect tenant isolation, user roles, consent and privacy controls;
- changed business circumstances can trigger a review without automatically changing the subscription;
- owners can inspect and correct the business information used to make recommendations.

The recommendation experience is not a separate upsell engine. Its success is measured by relevance, clarity, owner trust and whether it helps the business choose an appropriate setup—not by the number or value of paid capabilities selected.


### 13.7 Reuse existing onboarding and experience context safely

The implementation must inspect and build on the existing product foundations rather than create a parallel profile or recommendation system:
- `src/lib/industryTemplates.ts` provides industry starting configurations, workflow language, dashboard focus and default tools. These are personalization inputs, not proof that a capability is commercially sellable or ready.
- `src/pages/Onboarding.tsx` already captures an industry and lets the owner revise suggested workspace tools. Preserve the owner's ability to change these defaults.
- `src/lib/useExperienceContext.ts` centralizes business industry, staff count, complexity and the intersection of authorized tools with owner-selected workspace tools. Reuse its verified context where appropriate; do not treat its current headcount/module-count complexity heuristic as an approved commercial Business Scale rubric.
- `src/lib/useToolAccess.ts`, server-side entitlement checks, role permissions, RLS and `module_status` remain access/readiness controls. Workspace selection only curates presentation and must never grant paid access.

The new recommendation layer must keep four separate decisions explicit:
1. **Suggested for this business:** relevance based on industry, workflows, goals and evidence.
2. **Chosen by the owner:** the owner's selected workspace setup or paid capability choices.
3. **Available to buy:** published in the correct regional commercial catalog and compatible with the quote.
4. **Usable now:** released and ready, and the signed-in person is authorized by entitlement and role.

These states must not be collapsed into one boolean or inferred from a selected sidebar tool. In particular, a tool may be suggested but not sellable, sellable but not selected, or selected for presentation but unavailable to the current user under existing permissions. The UI must explain these differences without implying that selecting a navigation item purchases a capability.
