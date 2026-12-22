# Independent validation brief — CRM tenant/ownership correction (`2d298be`)

For the receiving session. This document exists so the correction can be
challenged **without** trusting the author's evidence. Every command and number
below was produced by running it; each can be re-derived from the repository plus
an empty PostgreSQL database.

Read §1 and §6 first. §6 records what this correction does **not** cover, which
is the part most likely to be mistaken for "solved".

## 1. What you are validating, and what the author asserts

Commit `2d298be` on `main`, **local and unpushed**. Author's claim, in its
strongest form:

> On the shipped schema, a member of business A could persist a deal owned by a
> member of business B; could hand any deal or lead to any person; and, because
> `leads` carried `leads_public_insert WITH CHECK (true)`, any signed-in user
> could write a lead into any business with any status or timestamp. Migration
> `20261222190000` closes those four edges plus lead intake, and
> `tests/database/46_crm_tenant_ownership_acceptance.sql` fails without the
> migration and passes with it.

That is the whole claim. It is **not** a claim that tenant isolation is complete
(§6), and it is not a release certification (§7).

## 2. Build the two databases yourself

Do not reuse the author's database. Build both.

```bash
docker run --rm -d --name pg-val -e POSTGRES_PASSWORD=test -e POSTGRES_DB=avenize postgres:15
DB="postgresql://postgres:test@localhost:5432/avenize"
psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql

# PATCHED — every migration in filename order
for f in $(ls supabase/migrations/*.sql | sort); do
  psql "$DB" -q -v ON_ERROR_STOP=1 -f "$f" || echo "FAILED $f"
done
# expect: no FAILED line (author measured 472/472)

# BASELINE — a SECOND database, same loop, skipping
#   supabase/migrations/20261222190000_crm_tenant_ownership_integrity.sql
# expect: no FAILED line (author measured 471/471)
```

A `FAILED` line on either build is itself a finding: if the chain does not apply
to an empty database, the correction cannot reach production.

## 3. Make the suite prove itself

```bash
# patched -> 12 "OK  A1..A12" notices plus
#   "CRM tenant + ownership acceptance: ALL ASSERTIONS PASSED", exit 0
psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/46_crm_tenant_ownership_acceptance.sql

# baseline -> a HARD FAILURE, not a pass:
#   ERROR:  A1 FAILED: a deal persisted with an owner from another business (1 rows)
psql "$BASELINE" -v ON_ERROR_STOP=1 -f tests/database/46_crm_tenant_ownership_acceptance.sql
```

If it passes on the baseline, the suite does not test what it claims and the
rest of this brief is void. If it fails on the patched database, the correction
is wrong.

Then run it twice on the patched database. It generates a unique fixture suffix
per run and must pass both times; a suite that passes only once is hiding
fixture coupling.

### 3b. Also make the revenue journey prove itself

`46_` covers the CRM edges in isolation. `48_` covers them **where they actually
get exercised**: a visitor's lead, an operator's quote, a customer's acceptance.
It is the suite that would have caught the two defects this session found, and
it carries two assertions that depend directly on the correction:

```bash
# patched chain -> "ALL JOURNEY ASSERTIONS PASSED", exit 0
psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/48_lead_to_quote_acceptance_journey.sql

# run 46 then 48 then 46 again on the same database: all three must pass.
# They share the CRM tables and must not depend on each other's fixtures.
```

Then prove the journey suite can fail, on the same database:

```sql
-- drop the authority rule and the journey must break at J2d
drop trigger crm_ownership_authority on public.leads;
--   -> ERROR:  J2d FAILED: staff transferred a lead to another person
-- restore it by re-applying 20261222190000_crm_tenant_ownership_integrity.sql
```

A note the author had to learn the hard way: an earlier version of J2d passed
with the trigger removed, because it targeted an `auth.users` id rather than a
`staff` id and the *reference* guard rejected it first. If you find an assertion
in this suite that cannot be made to fail, treat it as untested and say so.

## 4. Challenge matrix

Fill this in yourself, then compare with §5. Do not accept §5 as evidence.

| Area | Attempt | Expected on patched | Method |
| --- | --- | --- | --- |
| Tenant isolation | insert a deal with `owner_id` = staff of another business | refused (`42501`), **0 rows persisted** | as business-A member, `set local role authenticated` |
| Tenant isolation | update an existing deal's `owner_id` to another business's staff | refused, owner unchanged | read `owner_id` back |
| Tenant isolation | point `deals.contact_id` at another business's contact | refused, unchanged | |
| Tenant isolation | point `contacts.lead_id` at another business's lead | refused, unchanged | |
| Tenant isolation | set `leads.assigned_to` to another business's staff | refused, unchanged | |
| Ownership | plain `staff` member takes a deal (`owner_id` = self) | **allowed, persisted** | positive control |
| Ownership | plain `staff` member gives the deal to a colleague | refused | negative control |
| Ownership | `owner` transfers in-tenant | **allowed, persisted** | positive control |
| Ownership | any member releases (`owner_id = null`) | **allowed, persisted** | positive control |
| Privileged path | `offboard_staff` reassigns a departing member's records | **must still work** | the trigger must not break offboarding |
| Privileged path | event-bus write (`handler_propagate_capture`) creates a deal with **no JWT** | **must still work** | the trigger must authorize a session with no JWT |
| Lead intake | insert a lead into another business as `authenticated` | refused, target tenant row count unchanged | |
| Lead intake | insert a lead into another business as `anon` | refused | check the GRANT, not just the policy |
| Lead intake | insert a lead into **own** business as `staff` | **allowed, persisted** | positive control |
| RPC scope | `create_lead_request` on another tenant's lead | refused, foreign `status` unchanged | |
| RPC scope | `create_lead_request` on own lead | **allowed**, status advances to `contacted` | positive control |
| Policy surface | any `deals`/`contacts`/`leads` policy with `qual` or `with_check` = `true` | none | `select * from pg_policies where ...` |

The two "privileged path" rows are what an author is most likely to have broken
without noticing: `offboard_staff` writes `owner_id` from a `SECURITY DEFINER`
body, and the capture handler writes deals with no JWT. If the trigger denies
either, the correction has traded a vulnerability for an outage.

## 5. Author's measured results (verify, do not trust)

| # | Assertion | Baseline | Patched |
| --- | --- | --- | --- |
| A1 | deal cannot be created with another tenant's owner | **FAIL** | PASS |
| A2 | deal owner cannot be moved to another tenant | FAIL | PASS |
| A3 | deal cannot link another tenant's contact | FAIL | PASS |
| A4 | contact cannot link another tenant's lead | FAIL | PASS |
| A5 | signed-in user cannot insert a lead into another business | FAIL | PASS |
| A6 | lead cannot be assigned to another tenant's staff | FAIL | PASS |
| A7 | self-assignment allowed; unauthorized transfer refused | — | PASS |
| A8 | owner may transfer in-tenant; staff may release | — | PASS |
| A9 | `create_lead_request` cannot act on another tenant's lead | — | PASS |
| A10 | `create_lead_request` still advances the caller's own lead | — | PASS |
| A11 | in-tenant lead and deal inserts still persist | — | PASS |
| A12 | no permissive catch-all policy left | — | PASS |

A1-A6 show FAIL rather than "not run" because the suite aborts at the first
failure; **A1 is the only one actually measured on the baseline**. To confirm the
others are real rather than carried by A1, remove one guard at a time and check
that the corresponding assertion is the one that fails.

Regression comparison relied on: every `tests/database/*.sql` suite run against
both databases, failure sets diffed. Measured: 14 suites fail identically on
both (`01`,`02`,`03` need pgTAP `plan()`; `07` needs tax seed data; `10`-`13`
hit `audit_logs_business_id_fkey` while tearing fixtures down; plus
`14_operational_business_graph_e2e`, `16_cross_module_journeys`,
`19_beta_feedback_analytics_tenant_scope`,
`26_staff_active_flag_migration_reconcile`, `47_approval_business_scope`,
`64_seed_ai_roles_tenant_admin_guard`), and **zero** suites fail only on the
patched database. One suite (`05_capture_attachment_e2e`) failed on a second run
of the patched database and was investigated: it uses fixed UUIDs and fails the
same way on a second run of the baseline. Confirm that yourself before accepting
it — a re-run artifact is indistinguishable from a regression unless you test it.

## 6. OPEN FINDINGS — what this correction does not cover

The most important section. `2d298be` closes **four** edges. The same defect
class exists on a much larger surface, measured on the patched chain:

```
207 single-column foreign keys from public tables carrying a business_id into a
tenant-scoped parent (staff, contacts, leads, deals, quotes, lead_requests,
projects, invoices, meetings), across 139 child tables.
Guarded by a same-business trigger: 4.
```

Reproduce that count:

```sql
with parents(rel) as (values ('staff'),('contacts'),('leads'),('deals'),('quotes'),
                             ('lead_requests'),('projects'),('invoices'),('meetings'))
select count(*) total_edges,
       count(distinct cc.relname) child_tables,
       count(*) filter (where (select count(*) from pg_trigger t
                                where t.tgrelid = cc.oid and not t.tgisinternal
                                  and t.tgfoid::regproc::text like '%same_business%') > 0) guarded
  from pg_constraint c
  join pg_class cc on cc.oid = c.conrelid
  join pg_class pc on pc.oid = c.confrelid
  join pg_namespace n on n.oid = cc.relnamespace and n.nspname = 'public'
  join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
 where c.contype = 'f'
   and array_length(c.conkey, 1) = 1
   and pc.relname in (select rel from parents)
   and exists (select 1 from information_schema.columns ic
                where ic.table_schema = 'public' and ic.table_name = cc.relname
                  and ic.column_name = 'business_id');
```

Two of those unguarded edges were measured as exploitable **on the patched
chain**, before this handover:

| Probe | Attempt | Result on `2d298be` |
| --- | --- | --- |
| **P1** | owner of business A inserts a department with `head_id` = a business B staff row | **ACCEPTED, persisted** |
| **P2** | member of business A inserts a task with `project_id` = a business B project | **ACCEPTED, persisted** |

P2 sits directly inside Session 10's mandate: Tasks → Projects is one of the
cross-module edges the integration work is about, and it can currently point at
another tenant's project.

Correct statement of state:

> The four edges that carry ownership and routing authority were closed. The
> reference-integrity class is **not** closed: 203 further edges share the
> shape, and at least two are exploitable (P1, P2).

Triage so effort goes where it matters:

* **Tier 1 — authority edges.** A wrong-tenant value changes who owns, approves
  or is accountable for work: `approvals.requester_id`, `departments.head_id`,
  `departments.head_staff_id`, `budgets.created_by`, `commissions.staff_id`,
  `attendance_records.staff_id`, `tasks.project_id`, `tasks.assignee_id`,
  `claims.owner_id`, `business_risks.owner_id`. Same guard as CRM; P1/P2 show
  the mechanism works.
* **Tier 2 — attribution edges.** Display/join keys where RLS already stops the
  reader from reading the foreign row, so impact is invalid attribution and
  broken joins rather than disclosure (`audit_logs.staff_id`,
  `analytics_events.staff_id`, `announcements.created_by`, `*_created_by`,
  `*_reviewed_by`). Cheap to guard, low urgency.
* **Tier 3 — service-role only.** Written exclusively by definer paths or cron;
  a browser cannot reach them. Verify the writer before spending effort.

Do not close this by adding 203 triggers blindly: some edges are deliberately
loose (historical attribution must survive a person leaving), and a blanket
guard is how a legitimate offboarding reassignment gets blocked.

## 7. Release position (do not conflate with §3-§5 passing)

* Commit `2d298be`, branch `main`, **local and unpushed**.
* Migration chain 472/472 on an empty database.
* CRM acceptance 12/12 on the patched chain; fails on the baseline.
* TypeScript 0 errors; vitest 1395/1395; build clean.
* Production deployment: **none**. Production certification: **not established.**

`npm run avenize:governance` reports `RELEASE APPROVED`. That is a verdict over
repository gates and it does **not** override the outstanding release blocker
R1: the production build has no backend configured (`placeholder.supabase.co`),
so sign-in and every write fail for a real user.
`docs/release/CUSTOMER_ONE_INDEPENDENT_ASSESSMENT.md` is authoritative on
release state; its verdict remains **NOT CERTIFIED**.

## 8. What "done" means for you

1. Reproduce §2 and §3 on databases you built. Both directions are required:
   fail on baseline, pass on patched.
2. Fill in §4 yourself; report disagreement with §5 rather than assuming it.
3. Confirm or refute the two "privileged path" rows — they decide whether the
   correction is shippable at all.
4. Do not treat §6 as out of scope. Signing off "tenant isolation is fixed"
   after P1/P2 would certify a false statement.
5. State your verdict on `2d298be` alone, and keep the release verdict separate.
