# Avenize Customer-First Operating Doctrine

**Status:** Proposed operating standard for repository implementation and leadership adoption  
**Created:** 2026-12-26  
**Applies to:** Product, engineering, design, growth, sales, customer success, finance, operations and hiring  
**Authority:** Subordinate to `docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md`; it operationalizes, and does not silently amend, that constitution.

## 1. Purpose

Avenize exists to help people make meaningful progress in their businesses. We will not optimize for the appearance of progress while customers struggle to get value.

This doctrine converts seven founder concerns into operating controls:

1. Building in silence.
2. The perfection tax.
3. The cheap trap.
4. The friend-hire trap.
5. Chasing everything.
6. Forgetting the last customer.
7. The month-three quit.

It also guards against confusing activity with outcomes, scaling acquisition beyond service capacity, and allowing organizational distance to separate leadership from customers.

**Non-negotiable principle:** A customer who has trusted Avenize is an ongoing responsibility, not a completed acquisition event.

## 2. Operating rules

### 2.1 No building in silence

Before committing meaningful product capacity to a new problem:

- State the customer, the job they are trying to complete, the current workaround and the cost of that workaround.
- Review available customer conversations, support requests, product behaviour and lost-deal/cancellation evidence.
- Observe the workflow or speak directly with affected customers where practical.
- Record evidence separately from assumptions, interpretation and proposed solution.
- Test the smallest useful change with the intended customer before broadening scope.
- Record what was learned and what changed in the decision.

A major direction change requires a written problem statement and evidence from more than one perspective. Security, privacy, legal, reliability and urgent customer-harm fixes may proceed immediately; document the reason and validate the remedy afterwards.

Do not treat a loud request, one anecdote, competitor feature or internal enthusiasm as proof of broad demand. Do not treat silence as satisfaction.

### 2.2 No perfection tax

Work is divided into:

- **Must be correct before exposure:** security, privacy, authorization, data integrity, payment correctness, accessibility of critical flows, truthful claims and recoverability.
- **Must work for a controlled release:** the primary customer journey, clear failure states, support ownership, instrumentation and rollback/recovery plan.
- **Can improve through learning:** non-critical polish, optional configuration, secondary workflows and refinements.

Every initiative has an accountable owner, a customer outcome, a scope boundary, an acceptance test and a review date. Time-box discovery and implementation. If scope grows, explicitly remove or defer something else.

Release a small, safe, complete increment rather than waiting for an imagined perfect product. Never use speed as an excuse to lower the must-be-correct standard.

### 2.3 No cheap trap

Evaluate cost over the useful life of the decision, not only the initial invoice.

Before choosing a cheaper tool, provider, contractor or implementation, record:

- Total expected cost, including maintenance, migration, support and failure recovery.
- Security, privacy, reliability and compliance implications.
- Lock-in, portability and exit cost.
- Operational burden placed on customers or the team.
- What evidence would trigger replacement.

Choose the least costly option that meets the required standard. Do not buy enterprise complexity without a real need; do not accept fragile foundations to save a small amount today.

### 2.4 No friend-hire shortcut

Hiring and contracting decisions use role requirements and consistent evidence.

- Define the outcomes, skills, decision rights and working expectations before selecting a person.
- Assess relevant work, references and role-specific capability using the same criteria for comparable candidates.
- Disclose personal relationships or conflicts and use an independent reviewer for affected decisions.
- Agree deliverables, ownership, compensation, feedback and exit terms in writing.
- Review performance against the role, not personal loyalty or proximity to the founder.

Friends may be excellent colleagues. Friendship is neither a qualification nor a disqualification.

### 2.5 No chasing everything

Every proposed initiative must identify:

1. The customer segment and problem.
2. The expected customer and business outcome.
3. Evidence that the problem matters now.
4. Strategic fit with Avenize's universal core and industry-native adaptability.
5. Dependencies, cost, risk and opportunity cost.
6. The current priority it will displace, if capacity is full.
7. A measurable stop, continue or expand decision.

Maintain one visible prioritized portfolio. Limit concurrent strategic initiatives to the capacity the team can genuinely finish and verify. New opportunities enter the queue; they do not silently interrupt committed work.

Do not build a vertical, integration, AI feature or channel merely because it is fashionable or available. Let repeated customer evidence earn the investment.

### 2.6 Never forget the last customer

Every active customer has an accountable relationship owner, a known onboarding state, a route to support and a record of unresolved issues.

- Follow up after meaningful onboarding milestones.
- Acknowledge customer-reported problems and communicate ownership and next steps.
- Close the loop when a fix ships; ask whether it solved the original problem.
- Review cancellations, downgrades, inactivity and unresolved support cases.
- Keep existing customers informed when a change affects their workflow.
- Do not promise roadmap dates or capabilities that have not been approved and evidenced.

Customer information is used only for legitimate, disclosed service and product-improvement purposes, with appropriate access controls and retention. Customer obsession is not permission for surveillance.

### 2.7 Design against the month-three quit

The first 90 days are a deliberate customer-success journey, not a generic drip campaign.

| Period | Customer outcome | Required operating response |
|---|---|---|
| Day 0–1 | First meaningful business result | Guided setup, clear next step, human help when blocked |
| Days 2–7 | One important workflow becomes repeatable | Check setup friction, workflow completion and support needs |
| Days 8–30 | Customer can explain the value received | Review outcomes, unresolved problems and adoption barriers |
| Days 31–60 | Avenize fits more of the customer's real operating rhythm | Deepen only relevant workflows; confirm team participation and value |
| Days 61–90 | Customer has a clear reason to continue | Proactive value review, risk resolution and a customer-led success plan |

These are review windows, not assumptions that every business adopts at the same speed. Segment by business type, complexity, role and use case. Do not force extra modules or paid add-ons to manufacture engagement.

A customer who is inactive, blocked, disappointed or considering cancellation receives a helpful human response—not manipulative messaging or an automatic upsell.

## 3. Customer lifecycle operating system

The canonical lifecycle is:

**Discover → Qualify → Commit → Onboard → Activate → Adopt → Realize value → Renew / Expand / Exit → Learn**

Each stage must have:

- A defined entry and exit condition.
- A named accountable owner.
- Customer-visible next steps.
- A record of relevant interactions and unresolved issues.
- A safe recovery or escalation path.
- Evidence that the stage was completed.

Use existing canonical CRM, support/ticket, onboarding, task, notification, event, analytics and billing systems. Do not create a parallel customer database, activity feed, notification bus, task store or permission model. Before implementing a missing capability, map the existing schema, RPCs, events, UI and RLS boundaries.

A customer record must not be marked healthy merely because a user logged in, a message was sent, or a subscription payment succeeded.

## 4. Measurement contract

Establish a trustworthy baseline before setting numerical targets. Segment results by cohort, business type, acquisition source, plan and relevant customer profile. Publish denominators, time windows, exclusions and data freshness. Do not fabricate missing values or present small samples as reliable trends.

The leadership scorecard should include:

| Measure | Definition / interpretation |
|---|---|
| Activation rate | Eligible new businesses completing the defined first-value event ÷ eligible new businesses in the cohort |
| Time to first value | Elapsed time from account/business creation to first verified customer-value event |
| Workflow success | Intended workflow completions ÷ valid workflow starts, with failures and abandonment visible |
| Weekly active businesses | Distinct businesses completing a meaningful business action in the week; logins alone do not qualify |
| 30/60/90-day retention | Cohort businesses still completing a meaningful value event in the corresponding window |
| Customer-reported value | Customer-confirmed outcome, with source and date; never infer it from usage alone |
| Support responsiveness | Time to first meaningful human response and time to resolution, segmented by severity |
| Unresolved customer burden | Open customer issues, age, severity, owner and next promised update |
| Logo and revenue churn | Customer/business losses and recurring revenue lost, reported separately with cohort context |
| Expansion | Customer-approved expansion and retained value, not unsolicited upsell volume |
| Acquisition efficiency | Qualified acquisition cost and payback, connected to retained revenue rather than traffic or signup counts |
| Service reliability | Customer-impacting incidents, failed critical journeys and recovery time |

For retention, report both account-level and business-level measures where the data model makes them different. Define treatment of pauses, trials, refunds, test accounts, mergers and plan changes before comparing cohorts. A metric without a trustworthy source remains **not measured**, not zero.

### Required instrumentation properties

- Events are tied to the canonical business/customer identity and have clear definitions.
- Events are privacy-minimized and tenant-scoped.
- Retries and duplicate delivery do not inflate counts.
- Consent and purpose restrictions are respected.
- Source, timestamp, cohort and event version are available where required.
- Dashboards disclose missing coverage and stale data.
- Customer-facing value claims are supported by actual records or explicitly labelled customer statements.

## 5. Customer listening and feedback loop

Run a recurring Founder-Customer Review and a cross-functional customer review.

Review:

- Recent new customers and their first-value journey.
- Existing customers who are succeeding and why.
- Customers blocked by a product or service problem.
- Inactive and at-risk customers.
- Recent cancellations and lost opportunities.
- Repeated requests and workarounds.
- Whether previously shipped fixes solved the reported problem.

Maintain a feedback-to-decision record:

**Customer signal → Evidence → Problem statement → Decision → Owner → Delivery → Customer follow-up → Outcome**

A request may be declined or deferred. It must not disappear silently. Explain the decision to the customer when appropriate, and never promise that every request will be built.

## 6. Decision and investment controls

Use a short written decision record for material product, hiring, vendor and growth commitments.

Required fields:

- Decision and accountable decision-maker.
- Customer problem and evidence.
- Expected outcome and how it will be measured.
- Alternatives considered, including doing nothing.
- Full cost and capacity impact.
- Security, privacy, legal, reliability and brand implications.
- Dependencies and reversibility.
- Review date and stop/continue/expand criteria.

The founder and leadership team review the active portfolio regularly. A new priority must explicitly displace, delay or resource an existing one. Exceptions for urgent customer harm, security or legal obligations must be recorded and reviewed.

## 7. Distribution must not outrun delivery

Acquisition campaigns must be matched to the product's actual capacity to onboard and support the customers they attract.

Before materially increasing acquisition spend or campaign volume, confirm:

- Signup, authentication and recovery work on the intended customer journey.
- The promised product capability is available and accurately described.
- Onboarding can deliver first value.
- Support ownership and escalation capacity are clear.
- Billing, entitlements, cancellation and refunds behave correctly where applicable.
- Privacy, consent and measurement controls work.
- Current customer-impacting incidents and unresolved P0/P1 defects are understood.

If service capacity or critical journey reliability deteriorates, reduce or pause the affected campaign rather than hiding the problem or allowing a larger queue of disappointed customers.

## 8. People, ownership and accountability

Every strategic initiative and critical customer issue has one directly responsible owner, a decision-maker where different, and explicit collaborators.

Use a lightweight responsibility map. Avoid both founder bottlenecks and ownerless work. Delegation does not remove accountability; review evidence and outcomes, not confident status messages.

Performance reviews distinguish:

- Work proposed.
- Work implemented.
- Work tested.
- Work integrated.
- Work released.
- Customer outcome verified.

These are different states. No one may report a later state without evidence.

## 9. Operating cadence

| Cadence | Review | Required output |
|---|---|---|
| Weekly | Customer friction, onboarding blockers, support ageing, critical reliability and delivery commitments | Named owners, next customer updates and a short prioritized fix list |
| Monthly | Founder-Customer Review, cohort retention, customer-reported value, churn reasons, acquisition quality and spend | Decisions, customer follow-ups and portfolio changes |
| Quarterly | Segment fit, strategy, pricing/value, hiring capability, vendor economics and long-term risks | Continue / stop / change decisions and capacity plan |

Cadences are operating expectations, not excuses to wait before responding to an urgent customer or security issue.

## 10. Stop conditions

Pause the relevant launch, campaign or expansion when any of the following is true:

- A critical customer journey is known to be broken and no safe workaround exists.
- A security, privacy, authorization, payment-integrity or data-loss issue is unresolved.
- The advertised capability is not available or its claims cannot be substantiated.
- Customers are accumulating without an accountable onboarding or support owner.
- Support or service capacity cannot meet the commitments being made.
- Measurement is materially misleading or consent boundaries are not respected.
- A change would silently break existing customers' workflows or data.

A pause is a control, not a failure. Resume only when the issue is corrected and the relevant evidence is reviewed.

## 11. Implementation sequence and acceptance

This doctrine does not declare missing capabilities implemented. Repository work must proceed in evidence-backed increments:

1. **Inventory:** map existing customer lifecycle, CRM, support, onboarding, events, analytics, billing and retention components. Reconcile conflicting readiness documents.
2. **Baseline:** define event semantics and calculate trustworthy activation, time-to-value, workflow success, retention and support baselines from authorized, privacy-appropriate data.
3. **Close the service loop:** ensure every customer issue and onboarding blocker has ownership, status, next update and closure feedback using canonical systems.
4. **90-day journey:** implement missing customer-success touchpoints and at-risk review using existing customer and event records; do not invent health scores or silently trigger paid add-ons.
5. **Leadership scorecard:** expose trustworthy cohort and service measures with source, freshness, denominator and permission checks.
6. **Operating gates:** add prioritization, release-capacity, hiring and vendor decision templates to the relevant workflows and governance.
7. **Verify:** test intended customer journeys with realistic tenant fixtures, negative controls, permissions and persisted records; perform browser and production verification only through separately authorized environments and releases.

A work item closes only when its acceptance evidence is recorded. A document, UI, event name, migration or passing unit test alone does not prove a customer outcome.

## 12. What success means

Avenize succeeds when customers repeatedly accomplish important business work with less friction, more clarity and better outcomes—and can explain the value they receive.

We will not optimize for vanity signups, feature counts, commit volume, low initial cost, founder proximity or the appearance of busyness.

**Build with customers. Ship with discipline. Spend with intention. Hire on merit. Focus deliberately. Stay accountable. Earn the next 90 days.**
