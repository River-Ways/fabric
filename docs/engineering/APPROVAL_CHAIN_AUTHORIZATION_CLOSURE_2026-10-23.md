# Approval-chain authorization closure — 2026-10-23

Three pre-existing defects in the approval chain, found while verifying the
timesheet lifecycle end to end. All three are reachable on production. The
timesheet journey is the one that surfaced them, but the gate they sit on
covers every entity type routed through `approvals`.

Baseline: `main` @ `19ab766` (the deployed commit), plus this branch.

---

## 1. `authority_graph` was never populated — every approval was blocked

**Evidence**

`064_org_memory_authority_multicompany.sql` creates `authority_graph`, and
`can_approve` / `route_work` read it. Nothing writes it:

- `route_work` only *reads* it (it resolves an approver).
- The only `INSERT` in the whole migration chain is inside
  `reconcile_staff_offboarding_active_configuration` — the staff-offboarding
  transfer, which clones existing rows.
- No frontend code writes it. `GovernanceHub.tsx` reads it for display only.
- No trigger seeds it.

**Measured** after the canonical onboarding RPC:

```
create_business_and_owner('Real Biz','tech','Founder','Owner')  -> created
authority_graph rows for the founder                            -> 0
can_approve(business, founder, 'timesheet', 0)
  -> can = false, reason = 'no matching authority'
```

**Production** (read-only, `$SUPABASE_DB_URL`):

```
authority_graph_rows = 0
businesses = 38, staff = 38
```

**Consequence.** `enforce_approval_on_status_change` runs
`enforce_approval(..., p_blocking := TRUE)` on every transition into
`approved`. With no authority row, `can_approve` returns false and the trigger
raises. `submit_timesheet` succeeds — it writes the `approvals` row — and then
no one, including the owner, can approve:

```
ERROR:  Approval blocked: no matching authority
CONTEXT: PL/pgSQL function enforce_approval(uuid,uuid,text,uuid,numeric,boolean) line 42
         ... enforce_approval_on_status_change() line 28
         ... decide_timesheet(uuid,text,uuid,text) line 48
```

**Why the suite did not catch it.** `46_timesheet_approval_lock.sql` drives the
lifecycle with a direct `UPDATE timesheets SET status='approved'`. That never
touches the `approvals` row, so the enforcement trigger never runs. The
approval path — the one a real manager uses — had no coverage.

## 2. Any business member could self-grant unlimited approval authority

`authority_managing` (064) is `FOR ALL` with only a membership predicate and no
role check, and 998 blanket-grants INSERT/UPDATE/DELETE to `authenticated`.
Reproduced as an ordinary `staff` member:

```
insert into authority_graph(business_id, staff_id, entity_type,
                            authority_type, approval_limit, is_active)
values (<business>, <self>, 'timesheet', 'approve', NULL, true);
  -> 1 row inserted

can_approve(<business>, <self>, 'timesheet', 999999999)
  -> can = true, reason = 'within direct authority'
```

`approval_limit IS NULL` means unlimited, so a member could approve any amount
— including their own timesheet — directly through PostgREST.

## 3. `decide_timesheet` evaluated the requester, not the approver

`enforce_approval_on_status_change` resolves the actor from
`approval_actions.approver_id` (the pattern `Approvals.tsx` follows) and falls
back to `NEW.requester_id` when no action row exists. `decide_timesheet` never
inserted an action row, so the gate evaluated **the person who submitted the
timesheet** rather than the person approving it. With the submitter being an
ordinary staff member, approval was permanently blocked even once authority was
seeded. This also left no `approval_actions` record of who decided what.

---

## Fix

`supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_authority_graph_seed_and_escalation_closure.sql`

The filename sorts after every other migration (31 `z`s before it), which is
required: 998's blanket `GRANT EXECUTE ON ALL FUNCTIONS` and the `REVOKE`s have
to land before this file's grants.

1. **Seed it.** `seed_business_authority(business_id)` inserts one
   business-wide row (`entity_type = '*'`) for each active owner/admin/manager,
   idempotently. A `staff` trigger keeps it current as people join or change
   role, and the migration backfills every existing business.
2. **Teach the wildcard.** `can_approve` and `route_work` now match
   `entity_type = p_entity_type OR entity_type = '*'`, ordered so an exact
   entity-type row outranks the business-wide one. Per-type limits still work.
3. **Close the escalation.** `authority_managing` now requires `owner`/`admin`
   in the row's own business for both `USING` and `WITH CHECK`, and
   INSERT/UPDATE/DELETE are revoked from `authenticated` (SELECT kept — the
   organogram reads it). The seeding trigger and the offboarding path are
   `SECURITY DEFINER`, so they are unaffected.
4. **Record the decision.** `decide_timesheet` inserts the `approval_actions`
   row (mapping `approved`/`rejected` to the constraint's `approve`/`reject`)
   **before** flipping the status, so the trigger reads the real approver.
5. **Defence in depth.** anon EXECUTE is revoked from the session-required time
   RPCs (`start_time_tracking`, `stop_time_tracking`, `get_active_time_entry`,
   `request_time_off`, `approve_time_off`). Each already refused anon
   internally, so this was not exploitable — but the grant could not
   legitimately be used. Note the revoke must name `PUBLIC`: functions are
   granted EXECUTE to PUBLIC by default and `anon` inherits it, so revoking
   from `anon` alone leaves `has_function_privilege('anon', ...) = true`.

## Verification

**Fresh chain.** `477/477` migrations apply cleanly on `postgres:17`
(`scripts/check_migration_apply.py`, exit 0). The migration re-applies
idempotently.

**End to end** on the migrated database — the journey that was broken:

```
owner onboards via create_business_and_owner          -> created
authority_graph rows for the founder                  -> 1
worker (ordinary staff) authority rows                -> 0
worker: start_time_tracking / stop_time_tracking      -> t / t
worker submits the timesheet                          -> submitted
OWNER approves via decide_timesheet                   -> owner_approved = t
final status / locked                                 -> approved / t
approvals row status                                  -> approved
approval_actions rows                                 -> 1 (attributed to the owner)
```

**Escalation retry after the fix:**

```
staff self-grant -> ERROR: permission denied for table authority_graph
authority rows after the attempt -> 0
can_approve(staff, 'timesheet', 999999999) -> can = false
```

**Tenant isolation** — an outsider reads 0 authority rows.
**anon** — `start_time_tracking` raises `Not authorized`; all five RPCs report
`anon=false, auth=true`.

**Regression suite.** `tests/database/53_authority_graph_seed_and_escalation.sql`
— 13 assertions, wired into `scripts/verify-local-ci.sh` and
`schema-drift.yml`.

**Negative control.** With the seeding reverted (`drop trigger
staff_seed_authority; delete from authority_graph where entity_type='*'`), the
suite fails with exactly the six expected failures:

```
1. onboarding left the owner with no approval authority (authority_graph unseeded)
2. owner cannot approve: can=f reason=no matching authority
6. owner approval FAILED: Approval blocked: no matching authority
7. the timesheet did not reach approved + locked
8. the approvals row did not advance to approved
9. the approval was not attributed to the acting owner (audit gap)
```

Restoring the fix returns 13/13. The suite generates unique emails per run, so
it is re-runnable and usable as a control (a fixed address collides on
`users_email_key` and would fail for the wrong reason).

**Neighbouring suites** on the fresh chain: `45_timesheet_submit_authorization`
12/12, plus `46`, `48`, `51` all exit 0.

**Full local matrix:** `scripts/verify-local-ci.sh --all` → **68 PASS / 0 FAIL /
0 BLOCKED**, exit 0.
**Unit:** 1372/1372 (147 files).
**Governance:** `RELEASE APPROVED`, P0-P4 = 0 (contract manifest regenerated and
committed — the deterministic check diffs against git HEAD).

## Blast radius

`can_approve` is called by `enforce_approval`, which is called by
`enforce_approval_on_status_change` (BEFORE UPDATE ON `approvals`) and by the
`Approvals.tsx` pre-check. Widening the lookup to include `'*'` only adds
matches; the previous behaviour — no rows at all — was a total block. The
exact-entity-type row still wins, so any per-type limit configured by an
operator keeps applying.

## Remaining blocker

**Push blocked.** `GITHUB_TOKEN` returns `401` on `api.github.com/user`; the
push fails with "could not read Password". The commit is local:
`2d1324c` on `fix/rpc-authorization-gate-and-writer-closure`, 19 ahead of
`origin/main`. Needs a refreshed credential.

**Production apply.** These migrations are not yet applied to production
(`SUPABASE_DB_URL` is read-only here). Until they are, production still has
0 authority rows and approvals remain blocked.
