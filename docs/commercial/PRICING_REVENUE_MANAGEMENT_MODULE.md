# Pricing & Revenue Management — Architecture and Delivery Specification

Status: Proposed foundation; not production-enabled
Workstream: PRICING-GOVERNANCE-001
Branch: feat/pricing-revenue-management-foundation
Owner: River Ways authorised leadership
Last reviewed: 2026-12-30

## 1. Purpose

Establish a governed Pricing & Revenue Management capability without creating a second commercial source of truth or weakening Avenize's existing payment, subscription, entitlement, tenant-isolation, or audit boundaries.

The capability has two deliberately separate surfaces:

1. **River Ways internal Avenize pricing control** — manages Avenize's own global catalogue, currency policy, price publication, discounts, approvals, reseller terms, and commercial audit.
2. **Customer business pricing management** — allows each customer business to manage its own products/services, price lists, quotations, discount policies, and approvals.

These surfaces must not share authorization roles, data visibility, or privileged operations. A customer business must never gain access to River Ways internal commercial controls or another customer's pricing data.

## 2. Non-negotiable architecture

The existing commercial source-of-truth chain remains authoritative:

pricing_tiers → server-resolved checkout price → payment ledger → subscription → business_entitlements → module_plan_tiers/module_status

Do not create a parallel plan catalogue, payment ledger, subscription authority, or entitlement resolver.

Existing contracts remain in force:
- pricing_tiers is the runtime price authority.
- Checkout resolves price server-side; the browser never supplies an authoritative amount.
- Payment state comes from verified provider events and the canonical ledger.
- Subscription and entitlement changes follow the existing server-side lifecycle.
- Module access remains the intersection of plan entitlement, module readiness, and user authorization.
- Unknown modules fail closed.
- Existing locked-price and renewal contracts must be preserved.
- Money is stored and calculated using integer minor units, never floating-point arithmetic.

## 3. Authority boundaries

### 3.1 River Ways internal control

Only explicitly authorised River Ways platform/commercial roles may:
- propose catalogue changes;
- approve and publish price versions;
- manage currency conversion policy;
- create and approve discounts;
- configure reseller agreements and commission terms;
- inspect Avenize-wide commercial analytics;
- view the audit trail.

A person who proposes a change must not approve their own exceptional change. Catalogue publication, discount approval, refund approval, and reseller settlement require explicit permission scopes and separation of duties.

Platform-admin status must never be inferred from customer business roles, email domains, plan tier, or client-side flags.

### 3.2 Customer business pricing

Customer pricing data must be tenant-scoped and governed by the customer's own business roles and permissions. Customer users may manage only their own business's catalogue, quotes, discounts, and approval rules.

Customer pricing records must not be conflated with Avenize subscription prices in pricing_tiers.

## 4. Pricing policy inputs

The current working commercial assumptions, subject to final catalogue approval, are:

| Public plan | Canonical plan code | USD monthly working value | NGN working value |
|---|---|---:|---:|
| Starter | starter | $19.99 (provisional) | ₦29,985 (provisional) |
| Growth | team | $59.99 | ₦89,985 |
| Business | business | $149.99 | ₦224,985 |
| Advanced | pro | $299.99 | ₦449,985 |
| Enterprise | scale | Custom | Custom |

Nigeria conversion policy: **₦1,500 per US$1** as the internal catalogue conversion assumption, chosen to provide contingency protection. This is a pricing policy input, not a statement of the prevailing market exchange rate.

Annual USD/NGN values, Starter final price, Enterprise commercial terms, taxes, payment-provider fees, and rounding policy remain unapproved. Do not derive or publish annual prices until approved. Do not alter existing customer locked prices when a future catalogue version is published.

Public display names Growth, Advanced, and Enterprise must map to canonical database codes team, pro, and scale; do not create new database plan codes or resurrect retired aliases.

## 5. Price-book lifecycle

A governed price version should move through:

draft → review → approved → scheduled → published → superseded/retired

Each version must record:
- immutable version identifier;
- currency and billing interval;
- amount in integer minor units;
- canonical plan/product identifier;
- effective-from and effective-until timestamps;
- author, approver, and publication actor;
- approval decision and reason;
- policy/rate reference used for regional conversion;
- customer-impact assessment;
- previous version reference.

A published price version is immutable. Corrections create a new version with an auditable relationship to the prior version.

## 6. Discount and exception controls

A discount is a governed commercial object, not an edit to a displayed plan price.

Required attributes:
- unique identity/code;
- eligible plans, customers, regions, or channels;
- fixed amount or percentage and currency behavior;
- start/end dates;
- maximum redemption count and per-customer limit;
- stacking policy;
- maximum duration and renewal behavior;
- reason/business justification;
- requester and independent approver;
- audit events and revocation state.

Enforce discount limits server-side at quote creation and checkout. Reject expired, ineligible, over-limit, stacked-when-prohibited, or unauthorised discounts. Do not allow a salesperson to create, approve, and redeem their own exceptional discount.

## 7. Quote and contract integrity

Quotes must snapshot the exact catalogue/price version, currency, line items, discounts, tax treatment, validity period, and final amount used when issued.

A later catalogue update must not silently mutate an already-issued quote or a price-locked subscription. Quote acceptance and checkout must revalidate expiry and eligibility server-side.

## 8. FX and regional price controls

The currency policy must:
- keep the USD reference catalogue distinct from local-currency payable amounts;
- use the approved ₦1,500/USD assumption for the Nigerian working catalogue;
- make conversion, rounding, effective date, and policy version explicit;
- prevent browser-side conversion from determining payable amounts;
- prevent silent currency switching or renewal repricing;
- retain the actual currency and amount agreed at purchase;
- support controlled future rate changes with approval and an effective date.

A legitimate Nigerian business serving international customers is not, by itself, evidence of abuse. Controls should prevent unauthorised resale, credential sharing, and misrepresentation without blocking legitimate cross-border operations.

## 9. Reseller and commission governance

Reseller access is a formal commercial relationship, not a discount workaround. Require:
- approved reseller identity and agreement;
- authorised territories/channels;
- published price floor and permitted discount band;
- commission basis, accrual event, and settlement conditions;
- conflict-of-interest declarations where applicable;
- independent approval for exceptions;
- auditable attribution from quote to settled payment;
- clawback/reversal behavior for refunds and chargebacks.

A reseller cannot approve their own commission exceptions or change the underlying catalogue.

## 10. Audit and anomaly detection

Record append-only audit events for:
- price proposal, approval, publication, retirement;
- FX policy changes;
- discount creation, approval, redemption, revocation;
- quote issue, amendment, acceptance, expiry;
- subscription override and renewal exception;
- refund, credit, reseller commission, and settlement;
- permission grants and revocations.

Flag patterns for review, including repeated below-floor quotes, unusual discount concentration, refund spikes, repeated manual overrides, reseller/customer conflicts, duplicate identities, and unexplained regional price divergence. Alerts are investigative signals, not automatic findings of misconduct.

## 11. Delivery phases

### Phase 0 — Contract and code audit
- Trace the existing pricing_tiers schema, pricing RPCs, checkout functions, payment providers, subscription lifecycle, price locks, public pricing surfaces, and current tests.
- Identify every fallback price and duplicated commercial constant.
- Map platform-admin authorization and customer tenant boundaries.
- Produce a data-flow and permission matrix before schema changes.

### Phase 1 — Avenize internal pricing governance
- Add versioned proposal/approval workflow around the existing authoritative catalogue.
- Add discount policy and independent approval.
- Add append-only audit events and permission checks.
- Keep existing checkout and subscription contracts intact.
- Add server-side tests for unauthorized writes, self-approval, invalid discounts, stale quotes, and locked renewals.

### Phase 2 — Regional currency policy
- Implement approved FX policy versions and deterministic server-side conversion.
- Validate integer minor-unit calculations and provider currency compatibility.
- Preserve existing customer contracts and price locks.
- Add cross-currency, rounding, effective-date, and renewal tests.

### Phase 3 — Customer Pricing Management module
- Design a separate tenant-scoped schema and authorization model for customer product/service prices and quotes.
- Register the module using the existing module_plan_tiers and module_status mechanism.
- Start with ready=false; do not expose it as commercially ready until persistence, RLS, role checks, workflows, and end-to-end tests pass.
- Do not expose River Ways internal catalogue tables or privileged RPCs to customer tenants.

### Phase 4 — Reseller and revenue intelligence
- Add partner agreements, commission accrual/reversal, and governed settlement.
- Add anomaly monitoring and commercial dashboards only after canonical events are reliable.

## 12. Required verification

Before any phase is considered complete:
- schema/migration review and clean application in an isolated test database;
- RLS tests for cross-tenant reads and writes;
- role/permission tests, including platform-admin versus business-admin separation;
- server-side price and discount contract tests;
- idempotency and concurrency tests for approvals/redemptions;
- payment/checkout regression tests;
- locked-price and renewal regression tests;
- audit completeness tests;
- TypeScript/build/lint and relevant unit/integration suites;
- independent review of security-sensitive migrations and RPCs.

Production deployment, live catalogue updates, payment-provider synchronization, and customer subscription changes are separate release decisions. This specification does not authorize them.

## 13. Definition of done

The module is not production-ready merely because screens, tables, or migrations exist.

It is ready only when:
1. internal and customer surfaces are isolated;
2. one authoritative Avenize catalogue remains in use;
3. all writes are server-authorised and audited;
4. no unauthorised actor can approve their own exception;
5. checkout and renewal resolve deterministic approved prices;
6. customer data is tenant-isolated;
7. existing payment and entitlement contracts remain intact;
8. automated tests and independent security review pass;
9. required preview/live verification is recorded;
10. the release decision is explicitly approved.

Until then, classify work accurately as specified, implemented, tested, independently validated, or released.
