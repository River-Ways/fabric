# Customer-First Implementation Baseline — 2026-12-26

**Repository:** `River-Ways/fabric`  
**Inspection baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227`  
**Implementation branch:** `feat/avenize-customer-first-operating-doctrine-20261226`  
**Status:** Source-inspected baseline; not a live production audit. No customer records were read or changed.

## 1. Existing foundations — do not duplicate

| Capability | Existing source | What source inspection establishes | What remains unproven |
|---|---|---|---|
| Customer success accounts | `supabase/migrations/20260914222000_complete_business_os_customer_success_capacity.sql` | Tenant-scoped account table, lifecycle, owner, renewal, goals, touch dates and RLS policy exist in the inspected migration. | Live migration state, role-level access, real customer workflow and completeness. |
| Customer success actions | Same migration; `src/pages/CustomerSuccess.tsx` | Follow-up action table and UI queue exist; completion writes status and completion timestamp. | Ownership enforcement in the UI, overdue escalation, notification, action history and customer-visible follow-up. |
| Cross-entity integrity | `supabase/migrations/20260914223000_harden_business_os_cross_entity_bindings.sql` | Trigger checks that customer/contact/owner/action references stay within one business. | Negative-control execution and current production parity. |
| Customer success interface | `src/pages/CustomerSuccess.tsx` | Lists accounts, owners, lifecycle, renewals, NPS, next touch and open actions. | Rendered/browser journey, accessibility, real-world adoption and end-to-end evidence. |
| Support tickets | `src/pages/Tickets.tsx` | Ticket list/detail, status, priority, replies and internal notes are present in source. | Tenant/RLS proof, first-response and resolution SLA, escalation, external customer visibility, reopening and notification lifecycle. |
| Analytics | `src/lib/eventTracker.ts`, `analytics_events`, `record_analytics_event` | First-party event capture and business-attribution code exist. | Event completeness, consent/purpose handling, data minimization, tenant isolation, deduplication and trustworthy cohort definitions. |

## 2. Concrete defects and risks to resolve

### CS-01 — Health score is not yet trustworthy

Source findings in `src/pages/CustomerSuccess.tsx` and the original customer-success migration:

- `customer_success_accounts.health_score` is `NOT NULL DEFAULT 50`.
- `health_status` defaults to `at_risk`.
- The UI lets an operator type a score and select a status.
- `derivedHealth()` starts with the manually stored score (or 50) and subtracts fixed points for overdue next touch, near renewal and negative NPS.
- The displayed number is therefore not a validated predictive model and has no visible provenance or evidence breakdown.

**Required correction:** distinguish unknown, manually assessed and evidence-derived health. An unknown account must not silently receive a numeric score. If an operator enters an assessment, show who assessed it and when. If a deterministic score is later introduced, publish its inputs, weights, freshness, sample sufficiency and limitations. Never call it predictive without validated outcome evidence. Status must not be silently inferred from an arbitrary default.

**Acceptance:** new account with no evidence shows “Not assessed”; manually assessed state is labelled and attributed; insufficient data remains unknown; stale evidence is visible; deterministic calculations have unit tests and negative controls; cross-tenant access is denied.

### CS-02 — Follow-up accountability is incomplete

The UI fetches `owner_id` for customer success actions but the visible queue does not make the owner and escalation state prominent. A completed action is updated in the client and the list reloads; source presence alone does not establish that the customer received an update or that a follow-up loop closed.

**Required correction:** display accountable owner, due date, overdue state and next customer update. Use canonical tasks/notifications where possible; avoid a second task or notification system. Ensure assignment, reassignment, completion, cancellation and overdue handling are auditable.

**Acceptance:** every open action has an owner or an explicit unassigned queue; overdue actions are visible; status changes persist; duplicate/retry behavior is safe; a completed follow-up records the outcome and whether the customer was updated.

### CS-03 — Support service-level lifecycle needs end-to-end proof

`src/pages/Tickets.tsx` contains ticket statuses, priorities, replies, internal notes and a `first_response_at` field in its type. This is not proof of an operational SLA. The inspected page source does not establish a complete response/resolution clock, breach escalation, customer-facing status communication or feedback after resolution.

**Required correction:** inspect the canonical tickets schema, policies, RPCs, triggers and notifications before changing anything. Define severity-specific first-response and resolution commitments only after the business approves them. Build on the existing ticket lifecycle and event/notification systems.

**Acceptance:** realistic customer and staff journeys prove ticket creation, assignment, first human response, waiting, resolution, reopen, escalation, customer communication and feedback. Tenant and role negative controls must pass.

### CS-04 — Analytics must pass a security and quality review first

`src/lib/eventTracker.ts` records client events through `record_analytics_event`. The inspected `supabase/security/RPC_ATTACK_MATRIX.md` classifies `record_analytics_event` as `BIZID_UNGUARDED / P0` in that baseline.

This classification is a security-review finding, not proof of a live exploit or current production state. It is sufficient reason not to build retention dashboards on top of an unverified caller boundary.

**Required correction:** reconcile the attack matrix against the actual migration chain and current function definition, verify grants and caller membership, and add member/non-member/anonymous/cross-tenant negative controls. Review event metadata for unnecessary personal or sensitive content, consent and purpose boundaries, duplicate delivery and event semantics.

**Acceptance:** intended caller succeeds; non-member, anonymous and cross-tenant callers fail; event counts are idempotent or deduplicated as specified; consent-denied paths do not emit prohibited events; generated reports disclose missing data and freshness.

## 3. Implementation order

| Order | Workstream | Deliverable | Blocking dependency |
|---|---|---|---|
| 1 | Source and production truth | Reconciled schema, RLS, RPC, UI and deployment evidence for customer success, tickets and analytics | Exact current migration/function definitions and authorized environment |
| 2 | Health truth | No fabricated default score; provenance-aware assessment and evidence-derived states | CS-01 |
| 3 | Customer follow-up | Accountable action queue, overdue visibility, safe reminders and outcome capture | Canonical tasks/notifications audit; CS-02 |
| 4 | Support service | Ticket ownership, approved SLA policy, escalation and customer communication | Ticket schema/RLS/event audit; CS-03 |
| 5 | Measurement | Activation, time-to-value, meaningful weekly activity, 30/60/90-day retention and churn cohorts | CS-04 and event dictionary |
| 6 | 90-day customer journey | First-value, week-one, day-30, day-60 and day-90 review workflows | Verified onboarding and customer-success workflows |
| 7 | Leadership review | Customer evidence, retention, unresolved burden, support and acquisition-quality scorecard | Trustworthy persisted data and role-scoped access |

## 4. Required event dictionary

Do not add event names until each event has an agreed definition and verified producer. Candidate events to validate against existing events:

- `business_created`
- `onboarding_step_completed`
- `first_meaningful_workflow_completed`
- `customer_workflow_started`
- `customer_workflow_completed`
- `customer_workflow_failed`
- `customer_success_action_created`
- `customer_success_action_completed`
- `support_ticket_created`
- `support_first_response`
- `support_ticket_resolved`
- `support_ticket_reopened`
- `subscription_cancelled`
- `customer_value_confirmed`

For each event, specify actor, business scope, object reference, timestamp, source, deduplication key, allowed metadata and consent/purpose requirements. Never put message bodies, credentials, health details, or unnecessary personal data into general analytics metadata.

## 5. Baseline and target-setting rules

- First reconcile the current implementation and calculate a baseline from authorized, real records.
- Report cohort sizes, denominators, exclusions, time windows and missing coverage.
- Do not choose arbitrary activation, retention, NPS or SLA targets and present them as customer truth.
- Leadership may set explicit operating targets after baseline review; record the decision, rationale and review date.
- Distinguish business/account retention from seat/user activity and recurring-revenue retention.
- A login, email open, notification send or payment alone is not proof of customer value.

## 6. Execution and release boundaries

This branch is based on the inspected `main` baseline. It is an isolated documentation-first implementation slice.

- No merge, deployment, production migration, production secret change, DNS/payment change or customer-data mutation is authorized by this work.
- Do not update generated schema/contract manifests by hand; change generators and regenerate deterministically when code/migrations are later approved.
- Do not introduce a parallel customer database, ticket system, task store, notification bus or analytics store.
- Do not use production customer data for tests; use isolated synthetic tenant fixtures and negative controls.
- Mark every item separately as implemented, tested, integrated, released and production-verified. No state is inferred from source presence.

## 7. Definition of completion

The customer-first system is not complete until a realistic business can be onboarded, reach first value, receive owned follow-up, raise and resolve support issues, understand its progress, and remain supported through the first 90 days — with durable records, correct tenant boundaries, privacy-respecting measurement, accessible UI and independent verification.


## 8. CS-01 implementation update — health assessment provenance

**Branch implementation:** `src/lib/customerHealth.ts`, `src/pages/CustomerSuccess.tsx`, `tests/unit/customerHealth.test.ts`, and `supabase/migrations/20261226130000_customer_success_health_assessment_provenance.sql`.

Implemented in source:

- `health_score` is nullable and no longer defaults to 50.
- `health_status` defaults to `not_assessed`; the allowed state is added without deleting existing status values.
- New provenance fields distinguish `not_assessed`, `legacy_unverified`, `manual` and `evidence_derived`.
- Existing rows are preserved and labelled `legacy_unverified`; historic scores are not silently reinterpreted.
- A manual assessment requires a 0–100 score, an assessed status, a non-empty rationale and the current staff identity. Assessor and timestamp are stored.
- Editing unrelated account fields preserves the existing assessment provenance; explicitly clearing a manual assessment returns it to unknown.
- The UI shows unverified legacy values as unverified and excludes them from the verified at-risk count.
- Shared pure helpers define verified and at-risk semantics; unit tests cover legacy, unknown, manual-at-risk and incomplete assessment states.

**Not yet verified:** migration execution against the complete fresh migration chain, TypeScript/build/unit-test execution on the latest head, live RLS/tenant negative controls, rendered browser workflow, and production migration state. This is source implementation, not a release certification.

## 9. CI findings on the initial documentation PR head

The first PR-head run completed 14 workflows. Successful checks included Type Check, migration apply-clean, schema drift, unit tests, lint, UI/UX tests, CodeQL, capability foundation and standalone feature completeness.

Failures observed on that first head included:
- Edge Functions Type Check (the main app Type Check passed).
- Existing dependency advisories (DOMPurify and React Router high-severity findings in the locked dependency graph).
- Secret scanning found 62 historical repository findings; this requires triage by fingerprint and verified exposure, not blind suppression.
- Browser-storage audit reported existing findings in CookieConsent, metaPixel, Join and Onboarding.
- Security and certification gates failed; dynamic security scans were skipped.
- Operationalization reported generated repository changes that were not committed by CI.
- Brand and security gates also failed.

Those results predate the CS-01 implementation commits and must not be represented as validation of the latest head. Re-run the required checks on the latest head and separate pre-existing repository debt from regressions introduced by this branch.


## 10. CS-04 implementation update — analytics writer hardening

**Branch implementation:** `supabase/migrations/zzzzzzzzzzzz_secure_analytics_event_writer.sql`, `scripts/security_inventory.py`, generated security inventory/matrix, and `tests/database/44_analytics_rpc_actor_tenant_guard.sql`.

Source changes now:

- Remove the obsolete enum-category and legacy analytics RPC overloads, leaving the text-category signature used by `src/lib/eventTracker.ts`.
- Require a signed-in caller and bind `p_user_id` to `auth.uid()`; a caller cannot forge another actor's activity.
- Require active staff membership in the exact `p_business_id`.
- Use a fixed function search path and revoke execution from PUBLIC and anon; authenticated receives the canonical function grant.
- Bound event dimension lengths, duration and metadata size.
- Reject sensitive metadata field names recursively (credentials, contact details, financial/health data and message content).
- Update the security inventory generator to account for dropped RPC overloads, so removed functions do not remain in the generated attack matrix.
- Add a database regression script for legitimate same-tenant events, actor spoofing, sibling-tenant writes, anonymous execution, nested sensitive metadata, oversized payloads and overload count.

**Not yet verified:** fresh database replay, execution of database regression SQL, real JWT/RLS negative controls, actual production grants/function definition and latest-head security certification. The regression script is authored but has not been run against a database in this session.

**Important boundary:** this hardens event ingestion; it does not certify the entire analytics pipeline or prove retention metrics. Event producers, consent/purpose handling, event completeness, duplicate semantics, data minimization and cohort definitions still require separate validation.


## 11. CS-02 implementation update — accountable follow-ups

**Branch implementation:** `supabase/migrations/20261226140000_customer_success_action_closure.sql`, `src/pages/CustomerSuccess.tsx`, and `tests/database/45_customer_success_action_closure.sql`.

Source changes now:

- The existing Customer Success page has an owned follow-up queue with due dates, overdue and unassigned visibility.
- Staff can create and edit follow-ups using the existing `customer_success_actions` table; new UI-created actions require a customer, accountable owner and due date.
- Closing an action requires an outcome note and an explicit decision about whether the customer was updated.
- Completion records the staff actor, timestamp, outcome, customer-update attestation and channel where applicable.
- A database trigger rejects new transitions to `done` without required closure evidence and verifies the completion actor is an active member of the action's business.
- Existing completed actions are not retroactively invalidated. Existing open/unassigned actions remain visible for cleanup.
- Customer-update status is explicitly a staff attestation, not proof of provider delivery.

**Not yet verified:** fresh migration replay, database regression execution, rendered/browser workflow, notification delivery, automated overdue reminders, and real RLS/tenant negative controls. No automatic reminder or external customer message is claimed.


## 12. CS-03 implementation update — support SLA and escalation

**Branch implementation:** `supabase/migrations/20261226150000_support_ticket_sla_contract.sql`, `src/pages/Tickets.tsx`, and `tests/database/46_ticket_sla_policy_and_escalation.sql`.

Source changes now:

- Reuse the existing per-business `sla_policies` table; no parallel SLA policy store was created.
- Restrict policy visibility to business members and policy changes to owners/admins.
- Let owners/admins configure first-response, resolution and escalation targets by ticket priority. Targets use calendar hours, not business hours.
- Apply a selected, same-business, active, priority-matching policy to new tickets. The database calculates due timestamps. Tickets with no matching policy are explicitly shown as having no SLA; no arbitrary default target is invented.
- Scope ticket loading and creation to the current business. Corrected the existing ticket creation path to include `business_id`.
- Record first response only when a customer-visible staff reply is inserted; internal notes do not stop the response clock.
- Display SLA state and due timestamps. Eligible owners/admins/managers can manually escalate after the configured threshold; the database validates the actor and target, changes the assignee, and writes a ticket activity record.
- Ticket escalation is deliberately manual. No cron scheduler, automatic escalation, customer notification or delivery guarantee is claimed.

**Not yet verified:** fresh migration replay, database regression execution, RLS and role negative controls, UI/browser journeys, timezone/business-hours requirements, and production SLA policy configuration. The database test is authored but not run in this session.


## 13. First-90-day customer journey implementation update

New customer success account creation now offers an owned 30/60/90-day checkpoint plan. When enabled (default for new accounts), the creator must assign an owner. The existing `customer_success_actions` table receives three due-dated check-ins:

- Day 30: confirm first meaningful customer value and record friction.
- Day 60: review repeat adoption, team participation and unresolved barriers.
- Day 90: review outcomes and agree the next-quarter retention/success plan.

The plan is not silently created for an unassigned account. If account creation succeeds but checkpoint insertion fails, the UI reports the partial outcome and directs staff to create the missing follow-ups. These are owned tasks, not automated customer messages or proof of customer engagement. Automated reminders, customer notification delivery and cohort-based retention reporting remain separate verification items.


## 14. Governance tools added

- `.github/PULL_REQUEST_TEMPLATE.md` now requires customer evidence, observed-vs-assumed clarity, intended customer outcome, opportunity cost, accountable owner, total-cost considerations, existing-customer impact, release safety, support ownership and review/stop criteria. Internal-only work may mark customer sections N/A with a reason.
- `docs/operations/CUSTOMER_LISTENING_REVIEW_TEMPLATE.md` provides a structured founder/customer review and evidence-to-decision-to-follow-up loop without creating a parallel CRM or support store.
- `docs/operations/HIRING_AND_VENDOR_DECISION_TEMPLATES.md` provides consistent role scorecards, conflict disclosure, merit-based assessment and total-cost / exit-risk evaluation.

## 15. CS-01 database enforcement update

The health provenance migration now enforces provenance at the database boundary, not only in the UI:

- New unassessed records must have no score or assessment metadata.
- Legacy unverified values cannot be newly created or silently modified; they must be explicitly reassessed as manual.
- Manual assessments require a valid 0–100 score, non-unassessed status, rationale, timestamp and active same-business staff assessor.
- The unvalidated `evidence_derived` source is not accepted. A future evidence-derived score requires a separately validated model and migration.
- Added `tests/database/47_customer_health_provenance.sql` for defaults, invalid states and a valid manual assessment.

This remains source-authored test coverage; fresh-chain replay and database test execution are still pending.


## 16. CS-03 support reply identity hardening

The support migration also binds authenticated ticket replies to the current active staff member in the ticket's business. An authenticated staff caller cannot impersonate another teammate or forge a customer reply. The server-controlled service-role path remains available for customer-portal messages. Regression cases were added to the ticket SLA database test. First-response timing remains limited to non-internal staff replies.


## 17. Analytics producer privacy update

The client event producer no longer stores raw search queries or raw error messages / stack traces in analytics. Search events retain query length and result count only; error events retain a whitelisted generic error type. The database RPC also rejects metadata keys named `query` and other obvious sensitive fields recursively. This reduces, but does not eliminate, the need for event-by-event metadata review and consent/purpose validation.


The privacy boundary now applies to all three client analytics producers (`eventTracker`, `analytics.tsx` and `analyticsSafe`) through one recursive sanitizer. It removes sensitive keys, oversized free-form values and email-like strings while retaining safe event dimensions. The RPC independently rejects sensitive keys, email-like values and query-bearing page paths. Unit and database tests cover these behaviors. This still does not certify consent, purpose limitation or every event producer's semantics.


The ticket SLA migration now also makes first-response and resolution timestamps database-owned: only a verified, customer-visible staff reply can set the first-response clock; ordinary authenticated updates cannot fabricate or backdate it. Resolution time and the resolving staff member are recorded by the database on status transition, and reopening clears that resolution evidence. Escalation is rejected for resolved tickets or inactive/cross-business escalation targets. These controls have database regression cases; they remain unexecuted pending the latest CI run.


The customer-success action trigger now requires an owner and due date on newly created follow-ups and on transitions that change an open action's ownership/schedule. Legacy unassigned items remain visible for remediation, but cannot be completed until assigned and scheduled. Completion evidence cannot be erased after closure.


## 18. CI drift found and corrected

The first full PR run exposed two pre-existing workflow blockers unrelated to the customer-success code:

- The Brand Constitution gate still required the retired phrase “The Avenue for Business,” contrary to the approved public tagline. The checker and `index.html` metadata now enforce “Your business, in clear view.” The descriptive category remains “The Business Operating System.” This does not claim the separate legacy neutral-first color rules have been reconciled with the current full brand palette.
- Dependency Review supplied deprecated/non-SPDX license identifiers `GPL-2.0` and `GPL-3.0`; the workflow now uses valid SPDX identifiers `GPL-2.0-only` and `GPL-3.0-only`.

Latest-head reruns are required before either correction is considered verified.


## 19. Dependency security findings

The ASAL-5 dependency audit found high-severity advisories in the locked React Router 7.18.4 and DOMPurify 3.4.16 packages. The branch now requires React Router `^7.18.5` and locks `react-router`/`react-router-dom` to 7.18.5 plus DOMPurify 3.5.2. The React Router update crosses the advisory's fixed boundary; DOMPurify 3.5.2 includes the later 3.5.x security fixes. The lockfile metadata was updated from published package metadata; the next CI run must validate `npm ci` and rerun the audit before this remediation is considered complete.


The ticket clock boundary also protects ticket creation and escalation timestamps. Authenticated clients cannot backdate ticket creation, first response or escalation, alter due-date snapshots, or erase completed escalation/resolution evidence. Database triggers own these values; fixture-only historical timestamps remain possible for privileged test setup.


Customer-success completion attribution is now database-owned as well: the acting authenticated staff member must match the submitted actor, and completion/customer-update timestamps are stamped by the database rather than trusted from the browser. Completed evidence is immutable; further work requires a new follow-up.


Because the original contract seed migration may already be applied in existing environments, a separate incremental migration `20261226160000_customer_first_integrity_rules.sql` now upserts the ten new or redefined function rules into `integrity_rules`. Updating the historical seed file alone would not update installations that already recorded it as applied.


The Day 30/60/90 actions currently count from creation of the Customer Success account. They are a practical follow-up scaffold, not yet a verified customer-onboarding or first-value cohort clock. Before using them for retention reporting, anchor the schedule to a canonical onboarding-completed/first-value event and disclose the cohort definition.
