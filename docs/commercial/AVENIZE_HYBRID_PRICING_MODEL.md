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
