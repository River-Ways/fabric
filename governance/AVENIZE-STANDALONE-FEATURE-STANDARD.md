# Avenize Standalone Feature Completeness Standard

Version: 1.0
Status: Governing product-development standard

## Purpose

Avenize features must not be treated as complete merely because a screen, API, or happy-path workflow exists. Every major feature is developed as if it could be sold tomorrow as a serious standalone SaaS product, then gains additional value from Avenize's shared business graph, intelligence, automation, and cross-module context.

This standard is the permanent definition of feature depth for new work and the audit standard for existing work.

## The completion question

> If this feature were sold tomorrow as a standalone SaaS, would a serious customer consider it a complete product for its stated job?

If the answer is no, the feature is not complete.

## Required capability layers

Every applicable feature must be evaluated across these layers:

1. **Core workflow** — the primary job can be completed end-to-end.
2. **Data model / CRUD** — required entities, relationships, create/read/update/archive/delete behavior, validation, and lifecycle exist.
3. **Discovery** — search, filtering, sorting, pagination, saved views, and useful empty states where applicable.
4. **Detail / workspace** — users can inspect the full record, context, history, and related records needed to act.
5. **State machine** — statuses, transitions, invalid transitions, reopening/recovery, and terminal states are explicit.
6. **Ownership & permissions** — tenant isolation, role permissions, assignment, delegation, and server-side authorization are enforced.
7. **Notifications** — relevant in-app notifications plus supported outbound channels and user preferences.
8. **Automation** — deterministic triggers, rules, schedules, and safe retries for repeatable work.
9. **Escalation** — overdue, expiring, failed, or high-risk conditions have escalation rules and ownership.
10. **Auditability** — material actions, state changes, ownership changes, and outcomes are traceable.
11. **Documents / evidence** — files, evidence, verification, and secure access where the domain requires them.
12. **Reporting / analytics** — operational reporting plus outcome/value metrics appropriate to the domain.
13. **Bulk operations** — batch update, assignment, export, or other high-volume workflows where applicable.
14. **Import / export** — safe data portability where a standalone customer would reasonably require it.
15. **Integrations / API contracts** — external systems and machine-readable contracts where required by the domain.
16. **Error & recovery** — actionable errors, retries, idempotency, partial-failure recovery, and safe rollback.
17. **Responsive / accessibility** — usable on supported screen sizes, keyboard navigation, semantics, contrast, and loading/error states.
18. **Security** — least privilege, validation, secrets hygiene, abuse resistance, and secure data access.
19. **Tenant isolation** — no cross-business data leakage in UI, RPCs, APIs, storage, events, search, or background jobs.
20. **Data lifecycle** — retention, archival, deletion, restoration, export, and subscription/offboarding behavior where applicable.
21. **Configuration / administration** — customer-controlled rules, defaults, owners, thresholds, and administrative controls where appropriate.
22. **Testing** — unit/contract, integration, security/RLS, and realistic E2E coverage proportional to risk.
23. **Production observability** — health signals, structured errors, operational telemetry, and actionable incident visibility.

## Depth tiers

Each capability is classified as:

- **Essential** — required for standalone completeness.
- **Professional** — expected for a credible commercial product.
- **Advanced** — high-value depth that differentiates the product.
- **Avenize Intelligence** — cross-module reasoning, business context, next-best action, risk/revenue impact, automation, and measured outcome.

A feature cannot claim standalone completeness while an applicable Essential capability is missing.

Professional and Advanced gaps are tracked separately so they do not get confused with a fundamentally incomplete workflow.

## Domain-specific mini-products

Major Avenize features must expose their natural mini-products instead of collapsing everything into one generic dashboard. Examples:

- **Operational Intelligence**: Port/Demurrage Audit, COI Compliance, Silent Churn Recovery.
- **CRM**: lead management, pipeline, contact/account management, activity management, quote/order handoff, forecasting.
- **Meetings**: scheduling, room, participants, agenda, capture, transcript, decisions, actions, follow-up, CRM linkage.
- **Finance/Payments**: billing, invoices, payment attempts, reconciliation, refunds/adjustments, subscriptions, entitlement, investigation.
- **Revenue Intelligence**: source attribution, conversion, velocity, lost value, forecasting, recovery opportunities, outcome measurement.
- **Projects/Tasks**: project delivery, work management, dependencies, ownership, milestones, approvals, reporting.
- **Organogram/People**: organization structure, roles, reporting lines, permissions, assignments, workforce records and lifecycle.

These mini-products share Avenize's business graph; they do not become shallow merely because they live in one application.

## Avenize intelligence layer

After standalone capability is present, every major feature should connect to the shared intelligence chain where applicable:

`SIGNAL → DETECTION → RISK/OPPORTUNITY → ROOT CAUSE → OWNER → RECOMMENDED ACTION → AUTOMATION → OUTCOME → MEASURED VALUE`

Avenize-specific intelligence must never replace the underlying operational capability required to do the job.

## Status rules

Registry statuses are:

- `verified` — implementation and required evidence are present.
- `partial` — meaningful implementation exists but one or more required capabilities remain.
- `missing` — capability has not been implemented.
- `blocked` — implementation may exist but production verification is blocked by a dependency or environment condition.
- `not_applicable` — explicitly justified as irrelevant to this domain.

`partial`, `missing`, and `blocked` are not green states.

## Development gate

For new feature work, the implementation must update the standalone registry before claiming completion. The registry must identify:

- feature and mini-product name
- domain and route(s)
- required capabilities
- current status
- evidence/test references
- dependencies/blockers
- owner/action for unresolved gaps
- standalone completeness score
- Avenize intelligence coverage

The validator is deterministic and must never infer that an undocumented capability is complete.

## No false green

A feature is not marked `verified` because:

- a route renders;
- a component exists;
- a database table exists;
- an RPC exists;
- a unit test passes;
- a local environment works; or
- a happy path was manually demonstrated.

Those are evidence inputs, not substitutes for standalone completeness.

Production claims require production evidence.

## Change discipline

When a gap is found during feature work:

`Diagnose → Fix root cause → Test → Reproduce → Verify → Regression-test → Continue`

Do not hide gaps with UI placeholders, demo data, disabled controls, silent fallbacks, or optimistic status labels.
