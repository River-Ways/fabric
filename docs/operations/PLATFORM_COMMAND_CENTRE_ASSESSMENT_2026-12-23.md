# Avenize Platform Command Centre — Comprehensiveness Assessment

**Date:** 2026-12-23
**Question answered:** is the current admin surface critically comprehensive enough to be called the Avenize Platform Command Centre, and can parts of it be delegated to River Ways staff?
**Method:** every claim below was verified against the repository at `ee85366`, not inferred from documentation.

---

## 1. Verdict

**No. It is not critically comprehensive — and it cannot be delegated yet.**

The current surface is a competent **read-only observability console**. It is not a command centre, because a command centre must show platform *state*, explain what needs attention, and let the owner *act safely and verifiably*. Of those three, only the first exists.

| Dimension | State |
|---|---|
| Visibility (read) | Strong — 3 of 16 domains are genuinely good, 9 are partial |
| Control (write) | **Effectively absent** — one customer-facing mutation exists in the whole console |
| Accountability (audit) | **Absent** — no platform administrative action record exists at all |
| Delegation (Domain 16) | **Non-existent** — the gate is a single boolean |

The user's own diagnosis was correct: it reads as an advanced admin dashboard, not the operational nervous system of the platform.

Critically, the last two rows are not "missing features". They are the **preconditions** for the delegation requirement. You cannot delegate authority that is not attributable, and you cannot scope an authority that is binary.

---

## 2. What actually exists today (verified inventory)

### Surfaces

| Route | File | Lines | Purpose |
|---|---|---|---|
| `/riverways-admin` | `src/pages/RiverwaysAdmin.tsx` | 190 | 12-tab console |
| `/platform-ops` | `src/pages/PlatformOpsDashboard.tsx` | 812 | Realtime errors / incidents / integrations |
| `/builder` | `src/pages/BuilderDashboard.tsx` | 266 | Cross-business aggregate analytics |
| — | `src/components/riverways/SystemGovernanceSection.tsx` | 663 | Governance tab (read-only) |
| — | `src/components/riverways/ActivityPanels.tsx` | 417 | Nine read panels |
| — | `src/components/riverways/PaymentInvestigationPanel.tsx` | 139 | Payment stage checklist |

### Server-side authority

- **43 functions** gate on a platform-admin check (26 direct call sites).
- The gate is `is_riverways_admin()` returning `boolean`, resolved from a flat email allowlist (`riverways_admins`). A second, *separate* allowlist `platform_admins` feeds `is_platform_admin()` for `/builder`.
- **Two parallel platform-operator identities exist.** A person must be added twice to receive both the console and the builder analytics, and neither list carries a role, department, scope or expiry.

### The mutation inventory (the decisive number)

Across the whole admin surface there is **exactly one** write that touches a customer account:

- `riverways_assign_account_type` — an internal ops label; it does not suspend, plan-change, refund or revoke anything.

Everything else is incident/error bookkeeping (`resolve_platform_error`, `update_platform_incident`, `update_platform_threshold`, `upsert_platform_oncall`, `record_integration_check`).

**Not present anywhere as a server-side capability:**

| Requested command | Status |
|---|---|
| Block / suspend a user or business | **No RPC exists** |
| Restore an eligible suspension | **No RPC exists** |
| Plan off / revoke entitlement | **No RPC exists** |
| Refund via provider | **No RPC exists** |
| Sign out everywhere (for another user) | **No RPC exists** |
| View as user (time-limited, marked) | **No RPC exists** |
| Restart / retry a failed process | Per-tenant only; no platform-level control |

The buttons do not merely lack UI. **The authority to perform them does not exist in the database.**

### The accountability gap (P0)

- Zero platform administration functions write to `audit_logs`. Verified: no `riverways_*` or `platform_*` migration references the table.
- `audit_logs` (migration `038`) has the right shape — `old_values`, `new_values`, `user_id`, `action`, and a **nullable** `business_id` — so it *could* host platform rows, but nothing writes them for admin actions.
- The only record of an administrative act is `emit_platform_activity` into `platform_activity_events`, which is **sanitized operational telemetry**, not an audit record: no before/after values, no stated reason, no approver, no request reference.

Consequence: today, an administrative action against a customer is **not attributable with evidence**. Non-negotiable #3 ("complete accountability: every privileged action must be attributable, reasoned, recorded and independently verifiable") is not met.

### The delegation gap (Domain 16)

The requirement — assign part of the console to a new River Ways employee — is blocked by three structural facts:

1. **No platform identity model.** River Ways employees are not representable. `staff` is tenant-bound (`business_id` to a customer business); `tickets.assigned_to` references tenant `staff(id)`. A River Ways employee has no record anywhere except a bare email string in an allowlist — no department, position, manager, start date, employment status or onboarding state.
2. **Binary authority.** Granting an employee the console grants *all 12 tabs and all 43 gated functions*. There is no mechanism to give Finance the payments domain and nothing else, and no mechanism to expire it.
3. **No work-assignment substrate.** No table links a platform task to a River Ways employee, a customer, an incident, a required permission and a completion criterion. `tasks` and `tickets` are customer-tenant scoped.

---

## 3. Domain-by-domain scorecard (the 16-domain standard)

`STRONG` = real data, real server-side authority, usable.
`PARTIAL` = real data but incomplete, or read-only where action is needed.
`ABSENT` = no substrate exists.

| # | Domain | Score | Evidence / what is missing |
|---|---|---|---|
| 1 | Executive platform overview | PARTIAL | `riverways_admin_overview` returns businesses, active staff, recent errors, integration health, open incidents. No revenue, MRR, subscriptions, entitlements, growth, risks or outstanding actions. No single "what needs your attention" surface. |
| 2 | People and identity | PARTIAL | `riverways_user_activity`, `riverways_admin_list_accounts`. No session list, no verification state, no auth-method visibility, no password-recovery trigger, no forced sign-out, no access history, no account-status action. |
| 3 | Business and tenant management | PARTIAL | `riverways_org_activity` reads. No suspension, restoration, ownership transfer, or workspace-status action. |
| 4 | Revenue, payments, financial ops | PARTIAL | Strong read: `riverways_billing_activity`, `payment_closeout_report`, `riverways_payment_investigation` (7-stage reconciliation checklist), E2E-vs-production classification. Missing: refund, dispute, chargeback, reconciliation *action*. |
| 5 | Plans, pricing, entitlements | ABSENT as an admin capability | The pricing constitution enforces one catalogue and `can_access_module` answers per-tenant. There is no admin surface to grant, comp, extend, revoke or explain an entitlement, and no "why can/can't this business access X" explainer. |
| 6 | System health and error intelligence | **STRONG** | `platform_error_events`, `riverways_error_center`, `resolve_platform_error`, client + edge ingest, Sentry (DSN-gated), throttled dedupe, affected business recorded. |
| 7 | Incident and service management | **STRONG** | `platform_incidents`, tunable `platform_alert_thresholds`, `evaluate_platform_alerts`, `update_platform_incident`, `platform_incident_investigations`, on-call + paging (`platform_pages`). |
| 8 | Background operations and automation | PARTIAL | Per-tenant only (`automation_runs`, `automation_health`, retry/DLQ). No platform-wide view of cron executions, queues, stuck workflows, email/webhook delivery, and no "last success / next scheduled" surface. |
| 9 | Customer support and experience | **ABSENT** | `tickets` is tenant-scoped and `assigned_to` references tenant `staff`. River Ways cannot work a customer's case, and there is no customer-impact timeline. A scoped support workspace does not exist. |
| 10 | Security and access control | PARTIAL | `riverways_security_center` counts pre-auth failures from `security_audit_log`. No privileged-access inventory, no session revocation, no access reviews, no permission-change actions. |
| 11 | Governance and audit | **ABSENT** | See §2. No platform admin action record, no before/after, no reason, no export, no review history. **This is the P0.** |
| 12 | Integrations and communications | PARTIAL | `platform_integration_status` + `record_integration_check` (Paystack, Flutterwave, Termii, Resend, Supabase). No per-business configuration health, no secret-safe config inspection, no delivery-failure remediation. |
| 13 | Product and release management | **ABSENT** | No feature-flag/rollout control, no deployment history, no environment status, no maintenance mode, no rollback from the console (rollback lives in `deploy.yml`, operator-run). |
| 14 | Intelligence, adoption, performance | **STRONG** | `builder_dashboard`, `riverways_platform_analytics` (DAU/WAU/MAU/signups/module adoption), `sector_module_usage`, `onboarding_conversion`, `attribution_revenue`, `said_vs_used`. Honest measured-vs-unavailable labels. |
| 15 | AI and automation governance | PARTIAL | `riverways_ai_activity` stores metadata only (contents never stored — correct boundary). No cost tracking, no tool-permission inventory, no execution approval, no intervention control. |
| 16 | River Ways workforce and delegation | **ABSENT** | See §2 and §4. No identity, departments, scoped roles, work assignment, performance, onboarding, offboarding or delegation oversight. |

**Tally: 3 strong, 9 partial, 4 absent.** The gaps are concentrated exactly where they were diagnosed — control, accountability and delegation — and not in observability, which is why the console *feels* substantial while being unable to act.

---

## 4. Recommended architecture for Domain 16 (the delegation requirement)

This is the answer to "I must be able to assign some part of this to new River Ways staff."

### 4.1 Platform identity, separate from tenant identity

Do **not** reuse `staff`. River Ways is the platform operator; its employees must never appear inside a customer's tenant, and a customer's `staff` row must never confer platform identity.

```
platform_departments       (id, key, name, description, configurable)
platform_employees         (id, user_id -> auth.users, work_email, full_name,
                            department_id, position, manager_id,
                            employment_status, start_date, onboarding_status,
                            suspended_at, offboarded_at)
platform_permission_grants (id, employee_id, scope_key, granted_by, reason,
                            granted_at, expires_at, revoked_at, revoked_by)
platform_work_assignments  (id, title, description, department_id, assignee_id,
                            priority, due_at, linked_type, linked_id,
                            required_scope, deliverable, completion_criteria,
                            approval_required, status, evidence, closed_at)
platform_admin_audit       (id, actor_id, actor_email, action, target_type,
                            target_id, before_values, after_values, reason,
                            request_ref, outcome, occurred_at)  -- append-only
```

### 4.2 Replace the boolean with a scoped check

`is_riverways_admin()` stays as the owner-level check. A new `has_platform_scope(scope_key)` answers domain-scoped questions, and each of the 43 currently-gated functions is reviewed and re-gated to the **narrowest** scope that satisfies it (finance functions to `payments.read` / `payments.refund`, security functions to `security.read`, and so on). This is the function-by-function review that was asked for, and it is non-negotiable before any employee is added.

The two allowlists (`riverways_admins`, `platform_admins`) are reconciled into one identity: `platform_employees` with an `owner` scope held only by the designated owner.

### 4.3 The five delegation rules, enforced in the database

1. **Employment is not authority.** A `platform_employees` row grants nothing. Authority comes only from a `platform_permission_grants` row.
2. **No self-elevation.** Grant writes require `platform.grants.write`, are refused when `actor_id = employee_id`, and are refused when the target scope exceeds the actor's own.
3. **No audit mutation.** `platform_admin_audit` is append-only: INSERT via SECURITY DEFINER only, no UPDATE/DELETE policy, no client grants.
4. **Assignment is not permission.** A work assignment records `required_scope` but never creates it. A staff member without the scope sees the assignment and is blocked from the operation.
5. **Departure is a first-class transition.** Offboarding revokes sessions, revokes grants, transfers open assignments, and preserves all audit and assignment history.

### 4.4 The five delegable packages (what can actually be handed over)

Rather than 16 domains of access, delegate coherent operational packages:

| Package | Scope | Can do | Cannot do |
|---|---|---|---|
| Customer Support Operator | `support.*`, `accounts.read`, `payments.read` | Work assigned support cases, view account timeline, read payment history | Refund, suspend, change entitlements, view security reports |
| Finance Operator | `payments.*`, `billing.read` | Investigate payments, reconcile, initiate refunds **with approval** | Suspend accounts, change plans, view security |
| Security Operator | `security.*` | Investigate security incidents, review access | Touch finance, change entitlements, grant authority |
| Engineering Operator | `ops.read`, `ops.incident.*` | Inspect assigned incidents, retry eligible jobs | View customer financial records, change plans |
| Analyst | `analytics.read` | Read adoption/performance intelligence | Any mutation |

---

## 5. Delivery sequence

Mapped to the five stages, with the ordering constraint that **accountability precedes delegation**.

| Stage | Deliverable | Gate |
|---|---|---|
| **1. Foundation** | `platform_employees` + departments; scoped permission model; `platform_admin_audit` (append-only); function-by-function re-gating of the 43 gated functions; reconcile the two allowlists | No employee is added and no mutation is enabled until this is done |
| **2. Visibility** | Executive overview with revenue/subscriptions/entitlements/risks/attention queue; universal search extended to payments and audit; per-entity timeline (register to business to plan to payments to activity to errors to admin actions) | Read-only; safe to ship first |
| **3. Operations** | Controlled commands (block, restore, plan-off, refund, sign-out-everywhere, view-as) each with reason, approval where required, audit write, and post-condition verification | Each command requires its own explicit approval |
| **4. Workforce** | Department management, delegated packages, work assignment centre, monitoring, onboarding/offboarding, delegation oversight | Depends on Stages 1 and 3 |
| **5. Intelligence and assurance** | Dependency map, customer-impact analysis, decision/recovery centre, AI governance controls, direct RPC security tests, negative controls, revocation tests, certification | Includes the dangerous-case tests below |

### Assurance tests that must pass before certification

- Owner has authorised access; a River Ways employee cannot reach owner-only functions.
- Employee cannot elevate their own privileges (attempted grant of a scope they do not hold).
- Department boundaries enforced **server-side** — verified by direct RPC call, not by a hidden menu.
- Support cannot read security reports; Finance cannot perform account or security operations.
- An assignment does not confer permission (assignment present, scope absent, operation denied).
- Revoked employee cannot continue on an existing session or API credential.
- Offboarding preserves all historical audit and assignment records.
- Approval-required commands cannot execute without approval.
- Every privileged change produces an attributable immutable record with before/after and reason.
- **Negative controls:** each fix reverted must make its test fail.

---

## 6. The `is_riverways_admin()` audit finding

The existing broad gates were reviewed before being accepted as the foundation of the console. That review is now scoped:

- **43 functions** currently accept a single boolean.
- Reading functions are the majority and are individually justified.
- **The risk concentrates in the write and finance functions**, where "platform admin" is used as a synonym for "allowed to do anything": `payment_closeout_report`, `riverways_payment_investigation`, `riverways_assign_account_type`, `update_platform_incident`, `update_platform_threshold`, `upsert_platform_oncall`, `pending_payment_requests`, `confirm_plan_payment`.
- Two disjoint identity lists mean the *same* human can hold one without the other, and neither expires.

No function was found that grants a River Ways employee access to customer business data through the *admin* path — the admin RPCs return aggregates or explicitly scoped records. That boundary is intact today and must remain so once delegation is added, which is why every delegated scope is defined as a **narrowing** of `is_riverways_admin()`, never as a new path to tenant data.

---

## 7. Recommended immediate next unit

**Stage 1, and only Stage 1.** It is the binding constraint: delegation is unsafe until authority is attributable and scoped, and further console features add surface area that cannot be governed.

Concretely, in one approval-sized unit:

1. `platform_departments`, `platform_employees`, `platform_permission_grants`, `platform_work_assignments`, `platform_admin_audit` (append-only, RLS-denied, SECURITY DEFINER writes only).
2. `has_platform_scope(scope_key)` plus the `owner` scope; `is_riverways_admin()` retained as owner-level.
3. Re-gate the 8 write/finance functions named in §6 to narrow scopes.
4. Migrate existing `riverways_admins` and `platform_admins` rows into `platform_employees` with the `owner` scope, so nothing regresses on apply.
5. A security test suite with negative controls proving: employment is not authority, no self-elevation, audit immutability, scoped refusal on every re-gated function, and that the owner retains full access.

No customer-facing command is enabled in Stage 1. That keeps the production boundary intact while removing the blocker that makes everything else undeliverable.

---

## 8. Production boundary

This document is an assessment. It enables no production change.

- No migration in this document has been written or applied.
- No customer-facing command, refund, suspension or entitlement change is enabled by it.
- Enabling any command in Stage 3 requires its own explicit approval, with evidence per the Constitution: commit SHA, diff, tests, negative controls, independent validation.
- No existing security control is weakened, and no fake customer records are introduced.

---

## 9. Completion standard

The Command Centre is complete when, and only when, it can demonstrate end-to-end:

1. The owner sees platform state and what needs attention, with no fabricated figures.
2. A River Ways employee is onboarded, scoped, assigned work, monitored, and offboarded — with every step attributable.
3. A delegated employee is refused the operations they were not granted, verified by direct RPC call.
4. Every privileged action carries an immutable record with actor, reason, before/after and outcome.
5. A consequential action is approved, executed, verified as having taken effect, and recoverable if it went wrong.

Interface existence is not evidence of capability. The three facts in §2 — one customer mutation, zero admin audit rows, one boolean gate — are the current measure, and they must change before the word "complete" is used.

---

# 10. Stage 1 delivery (2026-12-23)

Stage 1 is implemented. It changes authority and evidence, not customer-facing
capability.

## 10.1 What shipped

| Artefact | Purpose |
| --- | --- |
| `supabase/migrations/20261223120000_platform_workforce_authority.sql` | Five authority tables, `has_platform_scope()`, the internal audit writer, the delegation RPC set, and the eight re-gated functions |
| `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_platform_workforce_authority_closure.sql` | Grant-order closure: internal writers and tables are not client-callable |
| `tests/database/65_platform_workforce_authorization.sql` | 94 assertions over 14 groups, each with a named negative control |

## 10.2 The five tables

| Table | Meaning |
| --- | --- |
| `platform_departments` | Configurable River Ways departments — nine seeded, no redeploy needed to add one |
| `platform_employees` | Employment identity, explicitly **not** authority |
| `platform_permission_grants` | The only source of authority: `(employee, scope)`, with `reason`, `expires_at`, `revoked_at` |
| `platform_work_assignments` | Delegated work; records the scope a task *needs*, never grants it |
| `platform_admin_audit` | Append-only record of every privileged action and every refusing scope |

All five are RLS deny-all and additionally have no client grant at all.

## 10.3 The twelve scopes

`platform.owner`, `workforce.manage`, `workforce.grants.write`, `payments.read`,
`payments.write`, `support.accounts.read`, `support.accounts.write`,
`ops.read`, `ops.incident.write`, `security.read`, `analytics.read`,
`compliance.read`.

`platform.owner` implies every scope. Every other scope grants exactly itself.

## 10.4 What the eight re-gated functions prove

`payment_closeout_report`, `riverways_payment_investigation`,
`riverways_assign_account_type`, `pending_payment_requests`,
`confirm_plan_payment`, `update_platform_incident`,
`update_platform_threshold` and `upsert_platform_oncall` now check a scope
instead of `is_riverways_admin()` / `is_platform_admin()`. A finance operator
can reconcile payments and is refused incident control. A support operator can
classify an account and is refused payment confirmation.

`is_riverways_admin()` is retained and now resolves to *holds
`platform.owner`*, so the 43 functions and the console that still call it keep
working with narrowed semantics. The two historical allowlists are migrated in,
so apply does not regress any existing operator.

## 10.5 Verified

- Fresh `postgres:15`, full chain: **471/471 migrations apply cleanly**.
- Both new files re-apply with exit 0 (idempotent).
- `tests/database/65_platform_workforce_authorization.sql`: **94 assertions
  pass** on that pristine database.
- Five negative controls each make the suite fail, and the clean run passes
  again afterwards:

| Control | Result |
| --- | --- |
| `has_platform_scope` reverted to the old boolean gate | suite fails (recursion — the old gate and the new one call each other) |
| `has_platform_scope` made permissive (`true`) | fails at "a registered but inactive employee holds no scope" |
| revocation ignored in the resolver | fails at "a revoked grant stops working immediately" |
| expiry ignored in the resolver | fails at "an expired grant confers nothing" |
| audit immutability triggers dropped | fails at "audit rows cannot be updated" |

## 10.6 One limit stated rather than glossed over

A refusal is persisted only when the function returns a denial payload. When it
`RAISE`s (the three `ops.incident.write` functions), PostgreSQL rolls the
statement back and the denial row goes with it — persisting it would need an
autonomous transaction, which this database does not have. The evidence for a
raising refusal is the `42501` itself. This is documented in the migration and
in the test, and the test asserts the guarantee it can actually keep.

## 10.7 Still not delivered — unchanged by this stage

Every customer-facing command in §3 (refund, suspend, restore, plan-off,
entitlement grant, view-as, sign-out-user) is still absent. The Stage 1 tables
exist to make those commands *enforceable* and *attributable* when they are
authorised individually. No need exists in the schema today for a command to
bypass the audit trail, and none was added.

Stage 2 (universal search and the owner command surface) is next, and it is
blocked on nothing in Stage 1.

---

# Stage 2 — Workforce Panel and delegated console access

Delivered in `20261223140000_platform_workforce_panel.sql` (+ its grant-order
closure), `src/components/platform/WorkforcePanel.tsx`,
`src/pages/PlatformWorkspace.tsx`, `src/lib/platformWorkforce.ts`, and
`tests/database/66_platform_delegation_adversarial.sql`.

The owner approved Stage 2 with two distinctions that drove every decision
here: **employment ≠ authority**, and **delegated access ≠ impersonation**.
Delegation is attributable, revocable, expiring and auditable; nobody ever acts
as somebody else.

## 11.1 What each of the 16 workstreams now has, and what it does not

| # | Workstream | Status |
|---|---|---|
| 1 | Staff directory | **Done** — register/list/detail with department, position, manager, start date, status, last-known identity link, live scope chips, open/overdue work |
| 2 | Departments | **Done** — keyed departments, provenance (`seeded`/`custom`), head, headcount, activate/deactivate |
| 3 | Roles and permissions | **Done** — the catalog is server-owned; grants are scoped, optionally expiring, revocable, and owner-only scopes cannot be granted by anyone but an owner |
| 4 | Work assignment | **Done** — title, department, assignee, priority, due, required scope, deliverable, completion criteria, approval-required flag |
| 5 | Work monitoring | **Partial** — progress, blockers, overdue and workload are live; *quality* and reopen-rate scoring are not implemented (no honest proxy exists yet) |
| 6 | Approval workflows | **Done for work** — submitted→approved/closed requires a supervisor; an assignee cannot approve their own item. Approval for customer-impacting commands belongs to a later stage because the commands themselves do not exist |
| 7 | Staff activity and accountability | **Done** — every action writes `platform_admin_audit` with before/after, reason, actor, outcome |
| 8 | Onboarding | **Partial** — invitation and identity establishment are **not** implemented; registration records the planned identity and flags "no account yet". The grant they hold becomes usable the moment they sign in with that address. Deliberately not faked |
| 9 | Offboarding | **Done** — suspends, revokes every scope, ends the employment record, keeps history; reinstatement exists for suspension and is impossible after offboarding |
| 10 | Delegation oversight | **Done** — who holds what, since when, why, who granted it, when it expires, next 30 days of expiries, grants with no expiry |
| 11 | Delegated console access | **Done** — `/platform-workspace`, panels derived from live grants |
| 12 | Universal search (delegated) | **Not started** — Stage 3 |
| 13 | Employee-side controls | **N/A** — employees act on their own grants only |
| 14 | Audit and reporting | **Done for delegation** — per-employee evidence, denied-action feed in the security panel |
| 15 | Multi-account / multi-entity | **Not started** — River Ways is a single platform operator today |
| 16 | Mobile / restricted surfaces | **Not started** |

Nothing above is claimed as done because a screen exists. Each row was proven
by the adversarial suite, which calls the database directly.

## 11.2 The delegation model, stated precisely

```
auth.users ──1:1── platform_employees ──< platform_permission_grants >── scope catalog
                          │
                          ├──< platform_work_assignments   (work, not authority)
                          └──  department_id / manager_id  (reporting, not authority)
```

* Authority is **only** a live grant: `revoked_at is null and (expires_at is
  null or expires_at > now())`, on an employee whose `employment_status` is
  `active`.
* `platform.owner` **implies every scope** but is itself owner-only: only an
  owner creates an owner, and the last owner cannot be removed.
* Headship (`platform_departments.head_employee_id`) and being an assignee are
  **relationships**, never scopes. G14 proves a department manager holds zero
  platform authority while still seeing their department's work.
* An assignment records `required_scope`. It does not confer it: the employee
  who lacks the scope can see and progress the *work item* but the underlying
  operation keeps refusing them (G5, G15).

## 11.3 Why delegated access is not impersonation

There is no "act as" mechanism anywhere in this stage. A delegated employee
authenticates as themselves; `platform_admin_audit.actor_email` is their own
work email; `platform_scope_denied` records their own identity. Impersonation
would require a second identity and a second consent model, and it is not part
of this stage.

The owner's answer to "what did this person do" is the audit trail plus the
per-employee detail view — not a shared account.

## 11.4 The fourteen required cases, plus two additions

The owner's list is covered group-by-group in
`tests/database/66_platform_delegation_adversarial.sql` (86 assertions):

| G | Case | Result |
|---|---|---|
| G1 | Employee with no grants | zero scopes, zero panels, own record readable, colleague's not |
| G2 | Employee with one narrow scope | exactly one panel, no write capability, no other panel |
| G3 | Finance attempting incident control | `42501` before any lookup |
| G4 | Support attempting payment confirmation | denial payload, and *not* a not-found response |
| G5 | Employee reaching another department | no work, no assignment mutation |
| G6 | Employee changing another's grants | grant/revoke/reprofile/suspend all `42501` |
| G7 | Expired grant | no scope, no panel, history shows `expired` |
| G8 | Revoked grant | recorded as revoked, not deleted |
| G9 | Suspended employee | no scope, no workspace, no panel |
| G10 | Offboarded employee | no scope, history preserved |
| G11 | Direct RPC access | internal helpers uncallable; `anon` cannot execute any panel |
| G12 | Stale session after revocation | same identity refused on the very next call |
| G13 | Cross-tenant | customer owner refused every surface; delegate cannot read a colleague |
| G14 | Department manager, owner-only ops | headship confers nothing; report/incident/department/assignment all refused |
| G15 | *(added)* work transitions | assignee cannot approve or close their own item; supervisor can; closed is terminal |
| G16 | *(added)* audit readback | every grant/revoke/suspend/offboard/transition recorded; trail cannot be rewritten |
| G17 | *(added)* reinstatement | restores the person, not revoked authority; offboarding is final |

## 11.5 Negative controls (five, each reverted after running)

| Sabotage | Caught by |
|---|---|
| `platform_heads_department` → always true | G5 (and G14's department boundary) |
| operations panel ignores `ops.read` | G1 — an unscoped employee was served a panel |
| `platform_supervises_department` → always true | G5 — a non-supervisor reached an assignment they do not own |
| `platform_employee_detail` → any employee | G1 — a colleague's record became readable |
| `platform_my_workspace` → a panel for everyone | G1 / G7 / G12 |

Each sabotage made the suite exit non-zero; restoring the migration made it
exit 0 with all 86 assertions passing.

## 11.6 The grant-order closure, and why it was already necessary in Stage 1

`998_create_all_missing_tables.sql:847` grants `EXECUTE ON ALL FUNCTIONS IN
SCHEMA public TO authenticated` and sorts **after** every timestamped migration.
A `REVOKE` in a `2026…` file therefore cannot hold. Stage 2 re-asserts its
revokes in a `zzzz…`-prefixed closure that sorts last (G11 asserts the internal
helpers are uncallable by a client).

## 11.7 What is still not built, stated plainly

* **Invitations.** The owner's workstream 8 asks for a secure invitation flow.
  Registration records the intended identity; there is no email, no token, no
  acceptance step. A person can only use a grant once they have signed in with
  that work address by another route. Not faked.
* **Refunds, view-as, sign-out-everywhere, plan-off, entitlement grants.** These
  are customer-facing commands. They remain Stage 3+ and none was added.
* **Quality scoring of delivered work.** Overdue/open counts are facts; "quality"
  is not measurable yet without inventing a metric.
* **Universal search across platform records.** Stage 3.

## 11.8 Honest limits of the Stage 2 evidence

* The adversarial suite runs against a bare `postgres:15` with the CI shim, not
  against production. It proves the guards; it does not prove production data.
* The frontend contract test is a source-shape test (`13` assertions): it locks
  "the interface is never the boundary" but cannot prove rendering.
* `verify:edge` remains BLOCKED locally because Deno is not installed in this
  environment; nothing in Stage 2 changed an edge function.
