# CRM foundation review — response and remediation

Status: remediation **verified locally**, applied to the migration chain, **not
deployed** (see §6). Written by the CRM review workstream that also owns the
Session 10 module-integration closeout. It is a response to an external review,
not a certification of the release: see the independence limits in §1.

## 1. What the review was, and what it is not

A reviewer supplied a static review of a candidate "CRM foundation" patch. The
review states plainly that it did not execute the code against PostgreSQL and
did not independently reproduce its own reproduction steps. It flags blocking
issues, the first of which is **V-1: tenant isolation and ownership
enforcement**.

Two consequences, both load-bearing:

1. **The review is an input, not evidence.** A static review can name a defect
   class correctly and can also describe code that is not in front of it. Every
   claim below was re-derived by executing SQL against a real PostgreSQL 15
   instance built from this repository's own migration chain. Where the review's
   specific findings cannot be applied, that is stated rather than papered over.
2. **The reviewed patch is not in this repository.** There is no `crm_companies`
   table, no migration that creates one, and the CRM branches in the remote
   (`feat/crm-sales-operating-system`, `feat/deskcomm-crm-sales-os`,
   `feat/deskcomm-crm-sales-os-final`,
   `feat/deskcomm-crm-sales-os-main`) contain zero files referencing
   `crm_companies`. Open draft PR #1022 is a narrower, different change (atomic
   lead→deal conversion). So the review's line-level findings cannot be
   "resolved" here — there is no such line in this tree.

What *can* be done, and was: take the defect **classes** the review named and
test whether the shipped CRM has them. It does. They are now closed, with a
regression suite that fails on the old schema and passes on the new one.

## 2. What was reproduced (V-1 and its siblings)

All three were reproduced on a database built from all 471 migrations, then
re-run on the same chain plus the fix.

### V-1a — a record could be pointed at another tenant's staff or contact

`deals.owner_id → staff(id)`, `deals.contact_id → contacts(id)`,
`contacts.lead_id → leads(id)` and `leads.assigned_to → staff(id)` are plain
foreign keys. Nothing constrained them to the same `business_id`, and every CRM
policy checks membership only. Measured on the unpatched chain: a member of
business A inserted a deal whose `owner_id` was a staff row of business B and
the row **persisted**.

### V-1b — ownership could be reassigned by anyone

No rule existed for who may hand a record to another person. A bridge between
two modules is an ownership change; with no authority rule, any member could
reassign any deal or lead, in or across tenants.

### V-1c — lead intake was open across tenants

`leads` carried `leads_public_insert` with `WITH CHECK (true)` for
`{anon, authenticated}`. `anon` held no `INSERT` grant, so that half was inert;
the authenticated half was live. Any signed-in user of any business could insert
a lead into **any other business**, with any `status`, `created_at` or
`converted_at`. Response-time and conversion numbers are computed from exactly
those columns, so an unauthenticated-of-any-tenant write is a measurement
integrity problem as well as a tenancy one.

### Adjacent defect, found in the same pass (not named by the review)

`create_lead_request` verifies that the caller belongs to the lead's business,
then updated the lead by `id` alone. It is safe today only because of the
earlier check; the `UPDATE` itself proves nothing, and any future edit that
moves the check would silently open a cross-tenant write. It is recorded here
because it is the same failure shape, not because the review named it: the
review text available to this workstream begins and ends with V-1, so no other
specific finding could be enumerated or addressed.

## 3. The fix

`supabase/migrations/20261222190000_crm_tenant_ownership_integrity.sql`.

**Same-business references (V-1a).** A `BEFORE INSERT OR UPDATE` trigger on
`deals`, `contacts` and `leads` (`crm_assert_same_business_refs`) refuses a
reference whose target row belongs to a different business, with
`errcode 42501`.

**Ownership authority (V-1b).** `crm_assert_ownership_authority` on `deals`
(owner) and `leads` (assignee). Taking a record yourself, and releasing it, need
no authority beyond membership — those are the ordinary ways work moves. Giving
a record to *another person* requires `owner`, `admin` or `manager` of the
record's business, which matches the `manage` permission the role matrix already
grants (and does not grant to `team_lead`/`staff`).

**Lead intake (V-1c).** `leads_public_insert` is dropped and replaced by
`leads_business_insert`: `INSERT` for `authenticated` with
`business_id IN (SELECT business_id FROM get_current_staff())`. No product path
inserts a lead as an anonymous user, so nothing legitimate is lost. A future
public intake form must go through a dedicated RPC that forces server-side
timestamps and status — a table policy cannot do that.

**Defence in depth (adjacent defect).** `create_lead_request` now updates the lead
with `WHERE id = p_lead_id AND business_id = v_business`.

### Why triggers and not only policies

RLS does not apply to a `SECURITY DEFINER` body, and these columns are written
by definer functions — `offboard_staff` reassigns ownership when a person
leaves. A policy-only fix would guard the browser and leave the server path
open. The trigger is the boundary; the policy change is scoped to the one
operation (`INSERT`) that policies actually govern here.

Internal writers (cron, event bus, edge functions under the service role) carry
no JWT. They are authorized by design, following
`zzzzzzzz_internal_writer_reachability_guards.sql`; a browser session must still
prove membership and authority. This matters: `handler_propagate_capture` and
`execute_automation_action` both write deals from the event bus with no JWT, and
neither sets an owner, so legitimate automated writes are unaffected.

## 4. Evidence

Suite: `tests/database/46_crm_tenant_ownership_acceptance.sql` (12 assertions).
Every assertion reads **persisted rows after the attempt**, because "the
statement raised" and "the database is correct" are different claims. Each
negative case is paired with a positive control, so a guard that blocks
everything cannot pass.

| # | Assertion | Unpatched | Patched |
|---|---|---|---|
| A1 | deal cannot be created with another tenant's owner | **FAIL** | PASS |
| A2 | existing deal owner cannot be moved to another tenant | FAIL | PASS |
| A3 | deal cannot link another tenant's contact | FAIL | PASS |
| A4 | contact cannot link another tenant's lead | FAIL | PASS |
| A5 | signed-in user cannot insert a lead into another business | FAIL | PASS |
| A6 | lead cannot be assigned to another tenant's staff | FAIL | PASS |
| A7 | self-assignment allowed; unauthorized transfer to a colleague refused | — | PASS |
| A8 | owner may transfer in-tenant; staff may release | — | PASS |
| A9 | `create_lead_request` cannot act on another tenant's lead | — | PASS |
| A10 | `create_lead_request` still advances the caller's own lead | — | PASS |
| A11 | in-tenant lead and deal inserts still persist | — | PASS |
| A12 | no permissive catch-all policy left on the three tables | — | PASS |

A1 is the reproduction: on the chain **without** the migration the suite aborts
with `A1 FAILED: a deal persisted with an owner from another business (1 rows)`.
On the chain **with** it, all 12 pass. A1–A6 are reported as FAIL rather than
"not run" because the suite stops at the first failure; A1 is the measured one.

Chain and regression evidence, fresh PostgreSQL 15, all migrations applied with
`ON_ERROR_STOP=1`:

| Check | Result |
|---|---|
| Full chain **with** the fix | **472/472 applied, 0 failed** |
| Full chain **without** the fix (baseline) | 471/471 applied, 0 failed |
| New migration applied a second and third time | exit 0 (idempotent) |
| Every `tests/database/*.sql` suite on the patched chain | 46 **PASS** |
| Same suites on the baseline chain | 46 **FAIL** (the negative control) |
| Failure sets compared, patched vs baseline | **0 regressions** |

Fourteen suites fail identically on **both** databases and are pre-existing,
unrelated to this work: `01`, `02`, `03` (pgTAP `plan()` not installed in this
environment), `07` (expects migrated tax seed data), `10`, `11`, `12`, `13`
(fixture teardown writes `audit_logs` for a business mid-delete),
`14_operational_business_graph_e2e`, `16_cross_module_journeys`,
`19_beta_feedback_analytics_tenant_scope`, `26_staff_active_flag_migration_reconcile`,
`47_approval_business_scope`, `64_seed_ai_roles_tenant_admin_guard`.

One suite, `05_capture_attachment_e2e`, failed on a *second* run of the patched
database and was investigated rather than assumed: it uses fixed UUIDs, and it
fails identically on a second run of the **baseline** database. It is a re-run
artifact, not a regression. Recording this matters — a suite failing only on a
re-run looks exactly like a regression introduced by the change under test.

Client side: `Leads.tsx` no longer offers an assignment control the database
would refuse. `canTransferOwnership()` in `src/lib/permissions.ts` mirrors the
trigger's role list, and `tests/frontend/lib/crmOwnershipAuthority.test.ts`
reads the migration and asserts the two lists are the same set — so drift
between UI and database fails a unit test instead of surfacing as an
uninterpretable error for a user.

## 5. Scope limit — this is four edges, not the class (measured)

Before anyone reads the fix as "tenant isolation solved", the measurement:

```
207 single-column foreign keys from public tables carrying a business_id into a
tenant-scoped parent (staff, contacts, leads, deals, quotes, lead_requests,
projects, invoices, meetings), across 139 child tables.
Guarded by a same-business trigger after this migration: 4.
```

So this migration closes the four CRM edges plus lead intake. The
reference-integrity class itself is **open**. Two further edges were measured as
exploitable **on this patched chain**, deliberately recorded rather than fixed
here because the receipt of this work was a bounded CRM correction:

| Probe | Attempt | Result |
| --- | --- | --- |
| **P1** | owner of business A sets `departments.head_id` to a business B staff row | **accepted, persisted** |
| **P2** | member of business A sets `tasks.project_id` to a business B project | **accepted, persisted** |

P2 is a cross-module edge in its own right — Tasks → Projects — so it belongs to
the module-integration workstream, not only to CRM. Triage guidance (authority vs
attribution vs service-role edges) is in
`docs/release/CRM_INTEGRITY_INDEPENDENT_VALIDATION_BRIEF.md` §6. Do not close the
class by adding 203 triggers blindly: some edges are deliberately loose, and a
blanket guard is how a legitimate offboarding reassignment gets blocked.

## 6. What this does not fix

* **The reviewed patch.** It is not in this tree, so its own findings are not
  addressable here. If it is to be merged, it must be re-reviewed against this
  tree after this migration lands — its ownership model would need to compose
  with these triggers, not duplicate them.
* **`PR #1022`** (atomic lead conversion) is a different, narrower change and is
  untouched by this work.
* **Legacy shapes.** `staff.manager_id` versus `reporting_structure`, duplicate
  `departments` columns, and the three parallel conversation stacks recorded in
  `docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md` remain as documented debt.
* **The fourteen pre-existing suite failures** listed in §4 are untouched.

## 7. Deployment state

Applied to the local chain and verified. **Not pushed, not merged, not
deployed** — this workstream does not certify its own work. Production remains
uncertified for the separate, still-open reason in
`docs/release/CUSTOMER_ONE_INDEPENDENT_ASSESSMENT.md` (R1: the production build
has no backend configured). Applying this migration to the live database needs
`SUPABASE_DB_URL`, the same gate as the rest of the pending chain.

## 8. Method notes worth keeping

* **A static review cannot be answered by agreement or disagreement.** The
  useful response is to test the named class against the code that is actually
  here. That turned "V-1 might apply" into a measured cross-tenant row and a
  suite that fails without the fix.
* **Pair every negative assertion with a positive control.** A trigger that
  blocks all writes passes every "is it refused?" test.
* **Read persisted rows, not statement outcomes.** "It raised" is not "it is
  correct".
* **Diff failure sets against a baseline database built without your change.**
  Sequential suites in one database leak state between each other; without the
  baseline comparison, pre-existing failures look like regressions and
  re-run artifacts look like regressions too.
