# Avenize — Claude Code Project Constitution

> Always-loaded operating brief for AI coding agents working on Avenize.
> Detailed contracts remain in the referenced documents.

Repository: akinsify00511-cpu/fabric
Product: Avenize — Business Operating System
Current production serving path: Cloudflare (transition state); intended authoritative hosting target: Vercel
Backend: Supabase
Payments: Paystack and Paddle integration paths
Email: Resend
Frontend/runtime: React + Vite + TypeScript + Capacitor

Never put credentials, service-role keys, API keys, customer secrets, or private test credentials in this file.

## 1. What Avenize is

Avenize is a Business Operating System, not a collection of disconnected CRM, Finance, HR, Projects and AI screens.

Core job:

> Give a business a reliable view of what is happening, why it matters, what needs attention, and what action should happen next.

Business modules are interfaces into one connected operating model.

Canonical relationships include:

- Lead → Request → Quote → Accepted Quote → Order → Revenue
- Campaign → Lead → Opportunity → Quote → Order → Revenue
- Meeting → Decision → Follow-up → Quote/Task → Outcome
- Goal → Objective → Project → Task → Result
- Invoice → Payment → Cash position
- Employee → Role → Goal → Work → Performance
- Inventory → Stock event → Order/customer impact
- Business event → Metric → Pattern → Recommendation → Action → Outcome

Do not create parallel islands when an existing canonical entity, relationship, event, task, document, meeting or intelligence layer can represent the concept.

Read AVENIZE_CONTRACT_REGISTRY.md and AVENIZE_INTELLIGENCE_ARCHITECTURE.md before architectural changes.

## 2. Authority hierarchy

When sources disagree, do not silently choose a convenient implementation.

Use this hierarchy:

1. Security/RLS and database-enforced invariants
2. Canonical contract registry and production contract manifest
3. Approved migrations and server-side state machines
4. Domain specifications
5. Product/design constitutions
6. UI implementation
7. Fallback/demo constants

The UI is never the authority for payment success, price, entitlement, tenant isolation, role authorization, subscription state, financial totals or intelligence evidence.

## 3. Non-negotiable principles

### Code is not production proof

Always distinguish:

CODE ≠ LOCAL ≠ LIVE ≠ REAL JOURNEY

Do not claim production readiness because TypeScript, build, migrations, mocks or local tests pass.

Use the repository's production reconciliation and real-journey gates.

### Truth before intelligence

Operations are authoritative. Intelligence interprets operational truth.

Never invent numbers, customers, causes, trends, financial outcomes, performance or recommendations. If evidence is insufficient, say so.

### Intelligence fails safely

Intelligence is best-effort and non-blocking.

An intelligence failure must not crash a business page, corrupt business data, grant access, bypass RLS, invent a fallback answer or prevent ordinary operations.

### Tenant isolation is absolute

Every business-scoped operation must respect canonical membership and RLS.

Do not introduce a second business identifier, query another tenant, bypass RLS with frontend checks, expose privileged records through intelligence, or weaken SECURITY DEFINER protection.

### Authorization is server-side

Frontend gates are UX only. Database, RPC and edge layers enforce membership, role, approval, platform privilege, payment state, entitlement and sensitive-data access.

Unknown capabilities fail closed.

## 4. Commercial architecture

The commercial chain is:

Catalog → Price → Checkout → Payment Ledger → Subscription → Entitlement → Usage → Value

Canonical objects:

- Sellable plans/prices: pricing_tiers
- Payment state: payment_transactions
- Payment idempotency: payment_webhook_events
- Subscription state: business_subscriptions
- Access state: business_entitlements
- Module entitlement: module_plan_tiers
- Module readiness: module_status

No second authority may be introduced.

Read docs/commercial/AVENIZE_COMMERCIAL_CONSTITUTION.md before changing pricing, billing, entitlement or usage.

## 5. Entitlements

A module is available only when both are true:

- entitled: the plan permits it
- ready: the module is production-wired and verified

The canonical access answer is can_access_module(business_id, module_key).

Unknown modules fail closed.

Never scatter plan checks through page components. Never let workspace selection grant access.

Read docs/data/AVENIZE_ENTITLEMENTS.md.

## 6. Pricing

Never hardcode customer-facing prices in React pages, checkout buttons, edge functions, emails, analytics labels or marketing copy when an authoritative catalog value exists.

pricing_tiers is authoritative.

Current repository architecture contains founding pricing, future pricing, price locking, NGN pricing and USD pricing.

A future increase must be a catalog/configuration change, not a code rewrite.

A founding subscriber with a locked price must retain the locked renewal price according to the subscription contract.

## 7. Usage and unit economics

Keep entitlement and consumption separate.

Potential meters include active seats, businesses/subsidiaries, storage, records, automation executions, API calls, integrations, reports, documents, intelligence operations and AI usage where applicable.

Do not meter something merely because it is technically measurable. A commercial meter needs a meaningful unit, value/cost relationship, entitlement rule and defined billing behavior.

Internal contribution should be understood as:

Revenue - payment fees - infrastructure - storage - email - variable intelligence cost = contribution

Use actual recorded costs where available. Label estimates as estimates.

## 8. Performance

Avenize's promise is fast understanding of business state.

Prefer:

Business operations → Events → Metrics → Stored intelligence → UI

Do not compute expensive intelligence on page render when a governed/stored result can be refreshed asynchronously.

Prefer one aggregate/RPC over many waterfall requests, indexed business-scoped queries, precomputed intelligence, bounded recursion, idempotent refresh and non-blocking instrumentation.

## 9. Sarah and intelligence

Sarah is an interface to Avenize business context, not a generic chatbot.

Sarah must:
- use only permitted business context;
- distinguish facts from interpretation;
- show evidence for business claims;
- say when data is insufficient;
- suggest actionable next steps;
- respect entitlements and permissions;
- never invent financial or operational data.

Actions use the same authorization and approval rules as ordinary application actions.

Read governance/AVENIZE-SARAH-CONSTITUTION.md and AVENIZE_INTELLIGENCE_ARCHITECTURE.md.

## 10. UX

Avenize should feel human, calm, premium, clear, approachable, business-native and mobile-first.

Avoid AI-slop aesthetics, noisy dashboards, gratuitous glass, decorative motion without purpose and unnecessary technical language.

Use progressive complexity. Expose more capability as team size, role, active modules and business needs justify it.

Read AVENIZE-DESIGN-CONSTITUTION.md and AVENIZE-BRAND-CONSTITUTION.md.

## 11. Development workflow

Before changing architecture:

1. Read the governing document.
2. Search for the canonical entity/function/event.
3. Decide whether the issue is missing, broken, duplicated, incorrectly wired or merely hidden.
4. Fix the root contract, not the visible symptom.
5. Add or update the smallest meaningful test.
6. Run the relevant gate.
7. Inspect the diff for contract drift.

Never create a second implementation because the first is inconvenient to call.

## 12. Common commands

Use repository commands rather than inventing new ones.

- npm run typecheck
- npm run lint
- npm run build
- npm run test:unit
- npm run test:e2e
- npm run test:ux
- npm run avenize:governance:check
- npm run avenize:governance:contracts
- npm run avenize:governance:security
- npm run avenize:governance:e2e
- npm run avenize:governance:report
- npm run avenize:brand:check
- npm run verify:cloudflare-build
- npm run reconcile:cloudflare-routing

For Supabase work, follow the migration and contract workflow. Do not invent ad-hoc production SQL when a migration is required.

## 13. Deployment

Vercel is the intended authoritative hosting/deployment platform. Existing Cloudflare production traffic remains in place during the controlled transition.

Do not disable Cloudflare, change DNS, promote Vercel or switch production traffic until the Vercel candidate has passed the required verification gates and the owner explicitly approves the cutover. Keep Vercel on Free/Hobby unless the owner explicitly approves a paid upgrade.

A provider build succeeding does not equal production success.

A release must correspond to an approved SHA and pass applicable type, test, schema/contract, edge-function, design, build, production and real-journey gates.

Do not deploy unrelated work while repairing another production issue.

## 14. Money path

Treat this as P0:

Pricing → Upgrade → Server-created checkout → Provider → Webhook → Payment ledger → Subscription → Entitlement → Access

For every change verify plan code, price, currency, billing cycle, server-side amount, idempotency, provider verification, ledger state, subscription state, entitlement synchronization, cancellation, renewal, refund/failure, email and analytics.

The browser return page is never the final payment authority.

## 15. State machines

Use existing server-enforced state machines. Do not introduce a second status vocabulary.

Canonical examples:

- Lead: new → contacted → qualified → converted/lost
- Request: new → processing → quoted → accepted/rejected
- Quote: draft → sent → viewed → accepted/rejected → expired
- Order: pending → confirmed → processing → completed/cancelled
- Payment: pending → processing → success/failed → refunded
- Subscription: trial → active → past_due → grace → cancelled/expired
- Recommendation: issued → acknowledged → accepted/rejected → acted → outcome_recorded

Transitions must be validated server-side.

## 16. Do not

Do not add fake data to make dashboards look complete.

Do not call a feature done because a component exists.

Do not bypass RLS to unblock UI.

Do not hardcode pricing.

Do not duplicate a canonical table or event.

Do not create a second payment ledger or subscription truth.

Do not make AI the source of financial truth.

Do not make intelligence block core operations.

Do not silently add external AI/analytics dependencies.

Do not remove safeguards because they make tests harder.

Do not change production configuration as a shortcut for a code problem.

Do not claim live behavior without live evidence.

## 17. Definition of done

A change is done only when:

- implementation matches the governing contract;
- relevant tests pass;
- no canonical source of truth was duplicated;
- security boundaries remain intact;
- pricing/entitlement behavior remains coherent when applicable;
- performance impact was considered;
- production state is not misrepresented;
- the diff is scoped;
- documentation is updated if the contract changed.

When evidence is unavailable, report blocked/unverified, not working.

## 18. Source documents

Start with:

- AVENIZE_CONTRACT_REGISTRY.md
- AVENIZE_INTELLIGENCE_ARCHITECTURE.md
- docs/data/AVENIZE_ENTITLEMENTS.md
- docs/domains/PAYMENTS.md
- docs/commercial/AVENIZE_COMMERCIAL_CONSTITUTION.md
- AVENIZE-DESIGN-CONSTITUTION.md
- AVENIZE-BRAND-CONSTITUTION.md
- governance/AVENIZE-SARAH-CONSTITUTION.md
- LAUNCH_GATE.md
- DEPLOY.md

Detailed domain documents remain authoritative for their domains.


## 15. Agent skill activation

Before non-trivial engineering work, read `.agents/AGENT_ENGINEERING_HARNESS.md` and the relevant skill under `.agents/skills/`. Load only the skills that apply to the current task; do not preload the full pack.

- All implementation and release-blocker work: `avenize-delivery`.
- Authentication, authorization, RLS, tenant isolation, payments, webhooks, secrets or sensitive data: `avenize-security`.
- UI, interaction, accessibility, responsive layout or motion: `avenize-interface`.
- Repository orientation and caller tracing: `context-engineering`.
- Approved work breakdown: `planning-and-task-breakdown`.
- Legacy behavior changes and regression coverage: `test-driven-development`.
- Thin vertical slices: `incremental-implementation`.
- Defect diagnosis: `debugging-and-error-recovery`.
- Non-trivial change review: `code-review-and-quality`.
- Independent challenge of assumptions and evidence: `doubt-driven-development`.
- Atomic commits and branch hygiene: `git-workflow-and-versioning`.

These Markdown skills are instructions, not proof of automatic activation. The agent must explicitly read the relevant file. The Avenize security/RLS contracts, domain constitutions and current owner decisions remain authoritative over generic examples.
