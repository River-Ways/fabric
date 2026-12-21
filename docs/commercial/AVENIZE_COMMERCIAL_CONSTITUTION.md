> **SUPERSESSION NOTICE (2026-12-21):** This file's fixed-tier-first pricing model is retained only as historical/backward-compatibility context. The canonical target model is [Avenize Hybrid Pricing Model](./AVENIZE_HYBRID_PRICING_MODEL.md): Foundation + selected Capabilities + Business Scale + Add-ons. Do not use legacy plan prices as the new model's rate card. Existing subscriptions remain protected; no live repricing is authorized.

# Avenize Commercial Constitution

Status: Canonical commercial architecture
Version: 1.0
Scope: Pricing, packaging, entitlements, usage, billing, payment economics and commercial behavior
Applies to: Web, mobile, API, admin, checkout, payment providers, emails, analytics and AI coding agents

## 1. Commercial purpose

Avenize is sold as a Business Operating System.

Customers are purchasing an operating environment that helps them run, understand and improve their business, not isolated screens.

Commercial architecture must preserve:

1. Customer value — what the customer buys is understandable.
2. Operational integrity — paid state maps deterministically to access.
3. Economic integrity — Avenize can understand revenue, variable cost and contribution.

Pricing is never a collection of unrelated frontend constants.

## 2. Commercial source-of-truth chain

Catalog → Price → Checkout → Payment Ledger → Subscription → Entitlement → Usage → Value

Canonical objects:

| Concept | Authority |
|---|---|
| Sellable plans/prices | pricing_tiers |
| Payment state | payment_transactions |
| Payment idempotency | payment_webhook_events |
| Subscription state | business_subscriptions |
| Access state | business_entitlements |
| Module entitlement | module_plan_tiers |
| Module readiness | module_status |
| Membership/tenant access | RLS + canonical membership functions |

No second authority may be introduced.

## 3. Current plan architecture

Current sellable plan codes in the repository:

- starter
- team
- business
- pro
- scale

Legacy/internal aliases exist for compatibility and are not automatically sellable.

### Current NGN catalog in code

| Plan | Monthly | Yearly | Included seats |
|---|---:|---:|---:|
| Starter | ₦15,000 | ₦150,000 | 5 |
| Team | ₦48,000 | ₦480,000 | 15 |
| Business | ₦112,000 | ₦1,120,000 | 30 |
| Pro | ₦186,000 | ₦1,860,000 | 60 |
| Scale | ₦380,000 | ₦3,800,000 | Unlimited |

These are the repository-configured founding prices, not a claim that they are the final strategic price architecture.

### Current USD catalog in code

| Plan | Monthly | Yearly |
|---|---:|---:|
| Starter | $19 | $190 |
| Team | $59 | $590 |
| Business | $149 | $1,490 |
| Pro | $299 | $2,990 |
| Scale | $699 | $6,990 |

These are current repository configuration. Any strategic repricing must be deliberate and must update the authoritative catalog and dependent tests/contracts together.

The database catalog is authoritative at runtime.

## 4. Founding pricing

The pricing engine supports:

- founding monthly price;
- founding yearly price;
- future monthly price;
- future yearly price;
- founding-period end;
- founding label;
- price locking.

A future increase is a catalog/configuration change.

### Price-lock invariant

A founding subscriber whose subscription is price locked retains the stored renewal price according to the subscription contract.

A future catalog price must not silently reprice an existing locked subscriber.

Never implement price increases by changing a React constant, browser amount, provider amount alone, label alone, or server price alone.

## 5. Pricing model

Avenize may combine:

### Base subscription

A business operating tier.

### Included capacity

Examples:
- seats;
- modules;
- automation;
- storage;
- intelligence;
- integrations;
- reporting;
- API.

### Usage

Meter usage only where the unit is meaningful and economically defensible.

### Expansion

Expansion may occur through:
- additional capacity;
- higher plan;
- additional business entities/subsidiaries;
- approved add-ons;
- enterprise requirements.

Do not add usage billing simply because it is technically possible.

## 6. Entitlement model

Access is:

PLAN ENTITLEMENT ∩ MODULE READINESS ∩ USER AUTHORIZATION

A plan may include a capability while that capability remains unavailable because it is not production-ready.

Rules:

1. Plan determines business entitlement.
2. Module readiness determines whether Avenize has actually wired the capability.
3. User role/RLS determines individual access.
4. Workspace selection only filters presentation.
5. Unknown modules fail closed.

The authoritative module access answer is can_access_module(business_id, module_key).

Do not duplicate entitlement logic in pages, routes, sidebars, hooks, mobile screens or AI tools.

## 7. Packaging philosophy

Plans represent increasing operating capacity, not arbitrary feature withholding.

Conceptually:

Starter — small operation establishing a central workspace.

Team — teams coordinating work across people and departments.

Business — multiple teams/functions operating together with stronger workflows and visibility.

Pro — growing/complex organization requiring advanced intelligence, governance and execution.

Scale — large, multi-entity or multi-subsidiary operations with stronger governance, identity, audit and support.

Actual feature availability is determined by module_plan_tiers.

## 8. Progressive complexity

Avenize should not force every customer to understand the entire Business OS.

Packaging and UX work together.

Expose capabilities, configuration, automation, intelligence, governance and integrations progressively as business size, role and active modules justify them.

## 9. Usage metering

Potential meters:

| Meter | Unit | Purpose |
|---|---|---|
| Active seats | seat-month | team capacity |
| Businesses | business/entity | multi-company capacity |
| Storage | GB-month | infrastructure |
| Records | governed record count | scale |
| Automation | execution | workflow capacity |
| API | request/event | integration |
| Documents | processed/stored | document workload |
| Reports | generated | reporting |
| Intelligence | governed operation | advanced analysis |
| AI | request/tokens/cost where applicable | variable AI cost |

Not every meter should be customer-billable. Some exist for capacity management, abuse prevention, cost accounting or product analytics.

## 10. Metering integrity

Every billable meter needs:

1. canonical event/source;
2. unambiguous unit;
3. idempotent recording;
4. period;
5. tenant/business association;
6. reset/renewal behavior;
7. customer-visible explanation if it affects billing;
8. duplicate-event tests.

Never meter a frontend click if the authoritative server transaction can determine the event.

## 11. AI economics

Avenize core intelligence is designed around deterministic analysis of the business's own operational history.

If external/paid AI is introduced, internal measurement should capture where applicable:

- business/tenant;
- feature;
- operation;
- provider/model;
- request ID;
- usage;
- estimated provider cost;
- latency;
- success/failure.

AI cost is not automatically a customer-facing charge.

## 12. Unit economics

Internal contribution:

Revenue
- payment processing
- taxes where applicable
- infrastructure
- storage
- email
- AI/variable intelligence
- other attributable variable costs
= Contribution

Use actual recorded costs where available. Label estimates.

## 13. Payment architecture

Payment contract:

Plan → Server Price → Checkout → Provider → Webhook → Ledger → Subscription → Entitlement

The browser may select a plan and billing cycle and request checkout.

The browser must not:
- set the payable amount;
- declare success;
- write the payment ledger;
- activate access;
- bypass provider verification.

Provider-specific behavior remains server-side.

Webhooks must authenticate, enforce idempotency, re-verify where required, transition the ledger, update subscription state and allow entitlement synchronization.

Email failure must never roll back successful payment settlement.

## 14. Payment state machine

Canonical payment state:

pending → processing → success

or:

pending → processing → failed

and:

success → refunded

Invalid transitions are rejected server-side.

## 15. Subscription state

Canonical lifecycle includes:

trial → active → past_due → grace → cancelled/expired

Cancellation must distinguish immediate cancellation and period-end cancellation.

Access follows subscription/entitlement state, not a frontend boolean.

## 16. Trials

A trial is server-side commercial state.

Never create a trial merely by hiding checkout, granting frontend modules, setting a local timestamp or assuming signup equals trial.

If a trial exists, it must have authoritative dates, entitlement-controlled access, deterministic expiry and normal payment conversion.

## 17. Discounts

Discounts are commercial state.

A discount needs:
- identity;
- eligibility;
- amount or percentage;
- currency behavior;
- validity period;
- stacking rule;
- maximum duration;
- audit trail.

Do not implement discounts by editing displayed plan prices.

## 18. Currency

Currency must be explicit.

Never assume NGN from locale alone. Never convert money in the browser for payment. Never silently convert a locked subscription.

Use integer minor units for authoritative money.

Examples:
- NGN: kobo
- USD: cents

Provider/catalog determines payable currency.

## 19. Tax

Tax must be explicit and auditable.

Where applicable preserve:
- pre-tax amount;
- tax amount;
- tax rate/rule;
- total;
- currency.

Authoritative financial totals are derived server-side from line items and commercial rules.

## 20. Checkout

Every published plan must have one coherent purchase path:

Pricing → Upgrade → authenticated checkout request → server-created provider transaction → provider → webhook → ledger → subscription → entitlement

A return URL is informational.

Authoritative result comes from server-side payment state and provider reconciliation.

## 21. Upgrade and downgrade

Plan changes must define:
- effective time;
- billing impact;
- entitlement change;
- proration behavior if supported;
- locked-price behavior;
- downgrade restrictions;
- capacity handling;
- data retention.

Never delete customer data because of a plan change.

If a downgrade leaves usage above the new allowance, enter a defined over-capacity state and guide the customer to resolve it.

## 22. Cancellation and termination

Cancellation is not deletion.

On termination:
- preserve contractual records according to retention policy;
- revoke access appropriately;
- retain required audit/payment records;
- provide export where promised;
- avoid uncontrolled data accumulation;
- do not silently delete business history.

Distinguish access ended, subscription ended, data retained, data exported and deletion scheduled.

## 23. Enterprise

Enterprise is not a disguised manual-payment escape hatch.

Contact-based handling is reserved for genuinely custom requirements such as negotiated terms, identity/security requirements, data residency, procurement, dedicated support or custom compliance.

If enterprise is presented as a sellable plan, it needs a real catalog and entitlement path.

## 24. Commercial analytics

Measure:

Discovery → Signup → Activation → Checkout → Payment → Revenue → Retention → Expansion

Do not optimize on page views, clicks or signups alone.

Core internal metrics include:
- signup conversion;
- activation;
- checkout initiation;
- checkout completion;
- payment success;
- revenue by plan;
- revenue by currency;
- revenue by source;
- retention;
- expansion;
- churn;
- failed payments;
- recovery;
- contribution.

Never fabricate attribution.

## 25. Pricing experiments

Experiments must not compromise the payment contract.

They may alter presentation, packaging, ordering or eligible offers.

Every experiment must resolve to an authoritative server-side price and entitlement.

Record enough metadata to determine what catalog/offer the customer purchased.

## 26. Plan recommendation

If Avenize recommends a plan, the recommendation must be evidence-based.

Consider:
- actual module usage;
- team size;
- business complexity;
- capacity consumption;
- observed operational needs;
- requested capabilities.

Do not recommend a higher tier merely because it is more expensive.

The objective is the minimum plan that adequately supports observed need, subject to commercial policy.

## 27. Pricing page

The pricing page is a read surface over the catalog.

It must:
- load authoritative pricing;
- identify billing cycle;
- identify currency;
- display applicable founding/future language;
- avoid invented features;
- avoid unsupported access claims;
- use the correct checkout path;
- handle temporary catalog-read failure honestly.

Fallback values may prevent a blank marketing page, but they cannot determine actual checkout price.

## 28. Commercial performance

Pricing/catalog reads should be cheap.

Prefer:
- one catalog read/RPC;
- safe caching for public catalog data;
- no per-plan waterfall;
- no payment-ledger queries for public pricing;
- no client-side entitlement calculation.

Checkout should be one server-controlled operation that creates or reuses an idempotent pending attempt.

Payment verification should be scoped reconciliation, not a business-wide scan.

## 29. Commercial security

Required:
- server-side price resolution;
- authenticated checkout;
- membership checks;
- provider signature verification;
- provider re-verification where required;
- idempotency;
- auditable ledger transitions;
- RLS;
- no privileged browser credentials;
- no client-controlled totals;
- no entitlement activation from browser callbacks.

Financial-integrity defects are release blockers.

## 30. Contract tests

Commercial changes should test as applicable:

Catalog:
- every sellable plan has valid pricing;
- currency is explicit;
- monthly/yearly values are valid;
- plan vocabulary matches entitlement vocabulary.

Checkout:
- client cannot set amount;
- invalid plan rejected;
- invalid billing cycle rejected;
- duplicate checkout is idempotent.

Payment:
- unsigned webhook rejected;
- duplicate webhook does not double-settle;
- provider mismatch does not settle;
- failed payment grants no access;
- successful settlement unlocks only through the authoritative path.

Entitlement:
- plan maps to expected modules;
- not-ready modules remain inaccessible;
- unknown module fails closed;
- role/RLS remains authoritative.

Price lock:
- founding subscriber renews at locked amount;
- new subscriber after price change receives active catalog price.

Cancellation:
- period-end cancellation preserves access until period end;
- immediate cancellation follows defined entitlement policy.

## 31. Change control

Any change to plan code, price, currency, billing cycle, seats, module entitlement, usage meter, provider, payment state, subscription state, price lock, trial, tax, discount, cancellation, refund or commercial analytics requires commercial-impact review.

The review must answer:

1. What changes?
2. Which source of truth changes?
3. What downstream systems consume it?
4. Which existing customers are affected?
5. What tests prove safety?
6. What live verification is required?

## 32. Anti-patterns

Never:
- hardcode prices in multiple files;
- make frontend pricing authoritative;
- scatter plan-name feature gates;
- create a second payment ledger;
- activate entitlements from a return URL;
- silently change a locked renewal price;
- charge in a currency different from stated checkout currency;
- use floating point for authoritative money;
- bill an unmeasured usage unit;
- invent usage caps solely to force upgrades;
- hide standard paid plans behind contact sales;
- delete customer data on cancellation without retention policy;
- treat signup as revenue;
- treat a payment attempt as revenue;
- treat AI output as financial truth.

## 33. Definition of done

Commercial work is complete only when:
- catalog is authoritative;
- checkout uses server-side pricing;
- payment ledger is authoritative;
- subscription state is coherent;
- entitlement synchronization works;
- usage behavior is defined where applicable;
- locked prices are preserved;
- analytics can trace the commercial event;
- security/RLS remains intact;
- relevant tests pass;
- required live verification is complete.

If live verification has not happened, label the state code-complete/live-unverified, never production-ready.

## 34. Related contracts

- AVENIZE_CONTRACT_REGISTRY.md
- docs/data/AVENIZE_ENTITLEMENTS.md
- docs/domains/PAYMENTS.md
- AVENIZE_INTELLIGENCE_ARCHITECTURE.md
- LAUNCH_GATE.md
- DEPLOY.md
- AVENIZE_SYSTEM_REALITY_REPORT.md

The database schema, migrations and server-side state machines remain the final enforcement layer.
