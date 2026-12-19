# Uncommon Capability Map

Status: assessment and sequencing. No capability below is claimed as built
unless a file or migration is named.
Method: read the tree, not the roadmap. Every verdict is anchored to a real
object in this repository.

## 1. The finding that changes the plan

The 15 capabilities are usually framed as 15 things to build. Measured against
this codebase, they are **not** 15 builds:

| Verdict | Count | What it means |
| --- | --- | --- |
| **COMPOSE** — the engine exists, scattered across surfaces | 4 | wire it into one contract; no new intelligence |
| **EXTEND** — the substrate exists, the detector/lifecycle does not | 6 | add rules over tables that are already populated |
| **BUILD** — genuinely absent | 5 | new table + RPC + surface |

That distribution matters. A team that starts from a blank-page list will
rebuild detection that already runs hourly in `pg_cron`, and will produce a
fourth place that says "your receivables are ageing". The constraint is not
intelligence; it is **composition and evidence**.

The other finding: several engines are built, scheduled and never surfaced.
`system_dependencies` has no UI. `reporting_structure` / `get_direct_reports`
have no UI. `early_warnings` is called from nothing in `src/`. Capability is
already being paid for and not delivered — the cheapest win in this document is
wiring, not building.

## 2. The map

| # | Capability | Verdict | Engine that exists | The actual gap |
| --- | --- | --- | --- | --- |
| 1 | Early warning | COMPOSE | `early_warnings`, `diagnose_business`, `classify_business_state`, `business_brain` | one contract: what / why / next / what to do |
| 2 | Dependency & vulnerability | BUILD | `system_dependencies` (table only, no UI) | concentration analysis, alternatives, UI |
| 3 | Continuity & recovery | EXTEND | `continuity_status`, `backup_runs`, `retention_policies`, `staff_offboarding_*` | emergency procedures, delegation, contact chain, recovery checklist |
| 4 | Knowledge preservation | EXTEND | `kb_spaces/pages/versions/permissions`, `organizational_memory`, `standard_procedures` | verified-vs-suggestion lifecycle, staleness, offboarding capture |
| 5 | Decision intelligence | COMPOSE | `decision_log`, `human_decisions`, `decisions_feed`, `claims` expected/actual | one canonical decision record binding options → approver → review → outcome |
| 6 | Obligation tracker | EXTEND | `legal_obligations`, `legal_contracts`, `sla_trackers`, invoice due dates | unified register; promises made in conversations |
| 7 | Process failure detection | EXTEND | `process_workflows`, `process_drift_findings`, `workflow_instances`, `automation_runs`, `handoffs` | delay / reassignment / rework analytics |
| 8 | Fairness & wellbeing | BUILD | `capacity_intelligence`, `OPS-001`, `attendance_records` | overtime, distribution, conflict signals, anti-surveillance policy |
| 9 | Customer relationship memory | COMPOSE | `entity_relationships`, `recursive_neighbors`, CRM, `customer_success_*`, `customer_risk_scores` | one timeline view; promises and complaints in one place |
| 10 | Profit leakage | COMPOSE | `profitability_leakage`, `pricing_opportunities`, `profitability_by_segment`, `compute_ebitda` | duplicate spend, unbilled work, inventory loss, subscription creep |
| 11 | Compliance readiness | BUILD | `legal_obligations`, `tax_*`, `vat_records`, `wht_records` | applicability by country/industry/size, calendar, evidence register |
| 12 | Integrity & fraud | EXTEND | `separation_of_duties_rules`, `check_separation_of_duties`, `audit_logs` + triggers, `anomaly_events`, `payment_transactions` state machine | duplicate-invoice, refund, record-change anomaly detectors |
| 13 | Opportunity intelligence | EXTEND | `opportunity_intelligence`, `discovery_*`, `content_opportunities`, `persona_*` | partnerships, tenders, grants — needs sourcing, must not fabricate |
| 14 | Maturity & growth roadmap | BUILD | `classify_business_state` (condition, not maturity), `feature_discovery` | a stage model derived from real signals + a capability ladder |
| 15 | Owner independence & succession | BUILD | nothing | dependency + knowledge + procedure coverage, measured |

## 3. Per-capability notes

### 1. Early warning — COMPOSE

`early_warnings(p_business_id)` (`063_intelligence_domains.sql`) raises exactly
two signals: overdue receivables and low stock. It is `STABLE SECURITY DEFINER`
and is surfaced in `IntelligenceHub.tsx` and `ExecutiveCockpit.tsx` — as a bare
list of two signals.

Meanwhile the harder reasoning already exists:

- `diagnose_business` — symptom (FACT) → cause (INFERENCE) → impact in currency,
  with six declared rules in `diagnosis_rules`.
- `classify_business_state` — 12 priority-ordered states.
- `business_brain` — one aggregator over state, pulse, diagnoses, next best
  action and value ledger.
- `detect_customer_inactive`, `detect_contracts_expiring`, `detect_payroll_due`,
  `emit_invoice_overdue`, `emit_project_delayed` — scheduled/triggered already.

The gap is a **contract**, not a detector. Each warning should answer four
questions in one object: what is happening, why it matters, what could happen
next, what to consider doing. Today those four answers live in four functions
and are rendered on four surfaces, or not at all.

Do not add a fifth detector framework. Add the composition and the missing
signals (cash runway to next expected revenue, supplier delay, concentration)
to the existing rule set.

### 2. Dependency & vulnerability — BUILD

`system_dependencies` (`068`) exists with `upstream_system`, `downstream_system`,
`relationship`. Three problems:

1. **No UI and no consumer.** It is a table nobody writes and nobody reads.
2. **Its unique key is `(upstream_system, downstream_system)` — business_id is
   not in it.** Two tenants cannot record the same dependency pair; the second
   insert collides with the first tenant's row.
3. It models *system* dependencies only. The dangerous ones are human,
   commercial and infrastructural: one person who knows how everything works,
   one supplier, one customer, one payment provider, one administrator, one
   location.

The useful capability is concentration analysis over data already present:
revenue by customer (`invoices`, `FIN-AR-001` already computes concentration),
spend by supplier (`purchase_orders`, `vendor_invoices`), payment rail
(`payment_transactions`), knowledge holders (`kb_page_permissions`,
`standard_procedures.owner`), access holders (`staff.role`, `api_keys`).

Deliverable: one `concentration_risk(business_id)` RPC returning ranked
dependencies with a share, a threshold verdict, the alternative that exists (if
any) and the contingency that is missing. Plus the `business_id` fix on the
unique key.

### 3. Continuity & recovery — EXTEND

`continuity_status` (`065`) is narrower than the name suggests: last successful
backup, restore tests, retention policies. That is *data* continuity.

Missing: the operating continuity. What happens if the owner is unavailable for
30 days, a supplier disappears, a location closes, a payment provider fails?
`standard_procedures` (`033`) can hold the procedures; `staff_offboarding_cases`
/`staff_offboarding_items` already model a checklist with items and completion —
the same shape a recovery checklist needs. Reuse it, do not invent a second
checklist engine.

### 4. Knowledge preservation — EXTEND

The container exists and is good: spaces, pages, versions, per-page permissions,
templates, comments (`kb_*`), plus `organizational_memory` and
`standard_procedures`.

Missing is the part that makes knowledge trustworthy:

- **verification state** — `verified | suggested | outdated`. A suggestion and a
  ratified procedure currently look identical.
- **staleness** — a procedure not reviewed in N months should say so.
- **capture at the moment of loss** — offboarding should prompt for the
  knowledge only this person holds, derived from the pages and procedures they
  own or last edited.

`kb_page_versions` already gives history; do not add a parallel versioning
scheme.

### 5. Decision intelligence — COMPOSE

More exists here than the capability list assumes:
`decision_log`, `human_decisions`, `decision_records`, `decision_audit_log`,
`decisions`, `decisions_feed`, and — most importantly — `claims` already carries
`expected_impact`, `actual_impact`, `linked_action_id` and
`recommendation_effectiveness`, which is the expected-versus-actual loop in
production.

The gap is that a *business* decision (hire, price change, supplier switch) has
no single record binding: context, options considered, expected outcome,
approver, review date, actual outcome. `claims` covers recommendations;
`decision_log` covers narrative. Neither is the whole record.

Deliverable: one `decision_record` surface that composes them, plus a review
prompt when `review_date` passes. Do not build a third decision table.

### 6. Obligation tracker — EXTEND

Pieces exist: `legal_obligations`, `legal_contracts.end_date` with
`detect_contracts_expiring`, `sla_trackers`/`sla_definitions`/`sla_policies`,
invoice due dates, `quotes.expires_at`, `delivery_orders`.

Missing is the register: one list of everything the business has promised or is
owed, with an owner, a due date and a status — customer promises, supplier
commitments, warranties, renewals, regulatory dates, payment commitments.
Conversation-derived commitments (meeting actions already extract some) are the
hard part and should be proposed for human confirmation, never auto-created.

### 7. Process failure detection — EXTEND

`process_workflows`, `process_drift_findings` (`067`), `workflow_instances`,
`workflow_runs`, `automation_runs` (with retry + dead-letter), `dead_workflow_findings`,
`handoffs`, `sla_trackers` — the raw material is present.

Missing detectors: repeated approval delay, task reassignment chains, work
returned for correction, a customer stuck between departments, activity with
cost and no output. Each is a rule over existing tables, not a new engine.

### 8. Fairness, wellbeing & sustainability — BUILD

`capacity_intelligence` (`063`) compares workload against the business mean;
`OPS-001` flags task overload; `attendance_records` holds the raw hours.

Missing: chronic overtime, unequal distribution across a team, unclear
responsibility (no owner on recurring work), cross-team conflict signals,
unrealistic expectations (target vs capacity), and development starvation.

This one needs a **policy decision before code**: the same data that supports
fairness also enables surveillance. The stance in this repository should be
explicit — aggregate and team-level by default, individual detail only to the
person and their manager, never a covert activity feed. See
`docs/domains/PEOPLE_PERFORMANCE_AND_DEVELOPMENT.md` §8 and §14.

### 9. Customer relationship memory — COMPOSE

`entity_relationships` + `link_entities` + `recursive_neighbors` (`060`) is the
generic edge model; CRM holds contacts, deals, activities; `customer_success_accounts`
/`customer_success_actions`, `customer_risk_scores`, `customer_cost_ledger` and
`portal_tickets` hold the service side.

Missing: one customer timeline that composes purchase history, preferences,
unresolved complaints, promises made and service history — with the promise
items read from the obligation register (#6) rather than duplicated.

### 10. Profit leakage — COMPOSE

Strongest of the fifteen. `profitability_leakage` already detects overdue
invoices, declining-margin customers, underpriced won deals and stale
receivables; `pricing_opportunities` splits high and low margin;
`profitability_by_segment` allocates cost; `compute_ebitda` gives the aggregate.

Missing detectors: duplicate expenses, unbilled work (delivered but never
invoiced), inventory loss/shrinkage, supplier and subscription cost creep.
Every one is a rule over `transactions`, `invoices`, `purchase_orders`,
`stock_movements` and `recurring_expenses`.

Critical labelling requirement: a *confirmed* loss (an invoice that was never
raised) and an *estimate* (probable duplicate) must never be presented with the
same confidence.

### 11. Compliance readiness — BUILD

Nothing computes applicability. What exists is record-keeping: `tax_configurations`,
`tax_rules`, `vat_records`, `wht_records`, payroll statutory lines, and
`legal_obligations` as a free-form register.

A real capability needs: country + industry + size + employee count + customer
type → applicable obligation set, a calendar, an evidence register, policy
review dates and audit preparation. The obligation content must be **sourced and
versioned**, not invented by a model, and the product must state plainly that it
does not replace legal or professional advice.

### 12. Integrity & fraud — EXTEND

The control plane is real: `separation_of_duties_rules` with
`check_separation_of_duties`, `enforce_approval`, `audit_logs` written by
`audit_row_change()` triggers, `security_audit_log`, `anomaly_events`,
`governance_audit_log`, and a payment ledger with an enforced state machine.

Missing detectors: duplicate supplier invoice, unusual refund, payment-detail
change, unusual record mutation, conflicting approval. All are queries over the
audit ledger and the payment ledger.

Non-negotiable framing: **an anomaly is a question, not an accusation.** Every
finding preserves the evidence and routes to a human; nothing is auto-sanctioned.

### 13. Opportunity intelligence — EXTEND

`opportunity_intelligence` (`063`) already finds dormant customers and
underutilised stock. `discovery_*` covers content and citation opportunities.
`persona_*` holds need signals.

Missing: partnerships, supplier alternatives, procurement/tender feeds, grants
and training schemes. Those require **external sourcing**. Until a source is
contracted, the honest output is "no sourced opportunities", never a generated
list of plausible-sounding grants.

### 14. Maturity & growth roadmap — BUILD

`classify_business_state` classifies *condition* (growing, stressed,
cash-constrained). That is not *maturity* (starting, establishing, scaling,
professionalising, preparing for investment or succession).

A defensible stage model can be derived from signals already present: modules
adopted (`usage_events`), headcount and structure (`staff`, `departments`,
`reporting_structure`), process formalisation (`standard_procedures`,
`automations`), financial controls (`journal_entries`, `reconciliation_runs`),
governance (`board_*`). The output is the *next* capability to add, not a
comprehensive checklist — a five-person business must not be handed an
enterprise gap list.

### 15. Owner independence & succession — BUILD

Nothing exists. Staff offboarding exists; owner offboarding does not.

The measurable question — "can this business operate without its owner for 30
days?" — decomposes into things already measurable: documented procedures
(`standard_procedures`), knowledge holders (`kb_page_permissions`), delegated
authority (`approvals`, `business_approval_config`), critical relationships
(CRM ownership), access (`staff.role`, `api_keys`), and single points of failure
(the dependency map from #2).

Deliverable: an independence score with the specific gaps that produce it, and a
succession pack. No new intelligence engine required — it is a composition of
#2, #3 and #4.

## 4. Recommended sequencing

Ordered by value per unit of work, not by ambition.

| Order | Capability | Why now | Cost |
| --- | --- | --- | --- |
| 1 | Early warning (#1) | engines already run hourly; only the contract and surface are missing | low |
| 2 | Profit leakage (#10) | highest direct financial value; four of eight detectors exist | low |
| 3 | Dependency map (#2) | unblocks #15; fixes a real multi-tenant key defect | medium |
| 4 | Obligation tracker (#6) | prevents missed commitments; pieces exist, register does not | medium |
| 5 | Knowledge preservation (#4) | reduces single-person dependence; container exists | medium |
| 6 | Decision intelligence (#5) | expected-vs-actual loop already exists in `claims` | low |
| 7 | Continuity (#3) | reuses the offboarding checklist shape | medium |
| 8 | Performance & development (separate spec) | see the dedicated spec; record layer is now real | high |
| 9 | Compliance (#11) | needs sourced content before it can be honest | high |
| 10 | Customer memory (#9) | composition over the existing graph | low |
| 11 | Process failure (#7) | rule-writing over existing workflow tables | medium |
| 12 | Integrity (#12) | extend detectors over the audit ledger | medium |
| 13 | Opportunity (#13) | blocked on external sourcing for the valuable half | medium |
| 14 | Maturity (#14) | needs the other signals to be trustworthy first | medium |
| 15 | Owner independence (#15) | composes #2, #3, #4; last by dependency | low once 2–4 land |

Two orderings differ from the source list, deliberately:

- **Dependency map moves up** because it is a prerequisite for succession and
  because its table currently has a cross-tenant key defect that gets harder to
  fix once data exists.
- **Performance & development moves down** not because it is less valuable but
  because it is the largest build and it now has a working record layer; it
  should follow the cheap compositions rather than compete with them.

## 5. What not to build

- **A sixteenth detection engine.** `diagnose_business` + `diagnosis_rules` is
  the rule home. New signals are rows in `diagnosis_rules` or new detectors
  feeding the same contract.
- **A second score.** `business_health_scores` is the composite. Capability
  scores must feed it or sit beside it with a clear name — never compete.
- **A second notification path.** Everything routes through `notifications`
  and the existing digest, with severity-based anti-spam.
- **A second audit log.** `audit_logs` + `audit_row_change()` already covers
  mutation history.
- **Any capability whose value depends on fabricated data.** External market,
  grant and benchmark content must be sourced and dated, or shown as absent.
- **A "business knows before the owner asks" feed built on a new pipeline.**
  `business_brain` already returns state, diagnoses and next best action in one
  call. The owner-facing promise is a presentation of that payload plus the
  composition work above.

## 6. The one-sentence version

Most of the intelligence already exists and is not surfaced; the work is to
compose it into one evidence-backed contract, close five genuine gaps, and
refuse to add a second engine for any of them.
