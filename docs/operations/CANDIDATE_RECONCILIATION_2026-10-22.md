# Pre-ads candidate reconciliation — 2026-10-22

**Status:** two competing candidates reconciled into one. Advertising gate
unchanged: **NO-GO**. Production freeze active; every check here was local or
read-only.

## Why this document exists

Two branches both called themselves the pre-ads release candidate, as **siblings**
off the same merge-base `a31bba7b`. Each was missing work the other had, and
each carried a different migration count. A release certificate cannot be
assembled from either one alone.

| candidate | SHA | migrations | merge-base |
| --- | --- | --- | --- |
| `release/pre-ads-final-certification` | `81395a8b` | **490** | `a31bba7b` |
| `reconcile/pre-ads-final-certification` | `46f8f73a` | **493** | `a31bba7b` |
| `fix/org-unit-write-boundary-convergence` (PR #592) | `b33e87d7` | 487 | — |

`origin/fix-592` and `origin/main` are both **ancestors** of the release
candidate, so it is a linear superset of them. The reconcile candidate is a
sibling: neither is an ancestor of the other.

The owner's 490 figure is the release candidate; the 487 figure was this
branch. Both were accurate — they were measuring different trees.

## What each candidate had that the other lacked

**release (490) had:**
- `81395a8b` — the fail-closed **ALTER-before-CREATE ordering preflight**
  (`scripts/check_convergence_order_dependencies.py`), which catches a
  convergence apply set whose `ALTER` runs before the `CREATE` that defines the
  column. Without it the payment-entitlement closure is silently ordered wrong.
- `c5fb25f7` — the read-only production reconnaissance findings.

**reconcile (493) had:**
- `230a7699` — **public-booking cross-tenant leak closure** (see below) and the
  account-deletion scheduler auth repair.
- `57b754ba` — browser-storage gate + its local-CI parity gap.

Neither was complete. This merge takes the release-side commits onto the
security-fixed candidate.

## The P0 this reconciliation found

`043_signatures_appointments_schema.sql` ships two RLS predicates that hold for
**every** role:

```sql
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT USING (business_id = (SELECT business_id FROM public.get_current_staff())
                     OR is_active = TRUE);
CREATE POLICY "appointments_public_select_by_ref" ON public.appointments
  FOR SELECT USING (booking_reference IS NOT NULL);
```

Neither predicate can identify a caller: anon has no staff row, so the first
disjunct is false and `OR is_active = TRUE` carries the whole decision; and
`booking_reference IS NOT NULL` is true for every real booking.
`041_business_insert_policy.sql` additionally leaves `GRANT ALL ... TO anon` on
`businesses` and `staff`, which includes `TRUNCATE` — and TRUNCATE is not
subject to row-level security at all.

**Measured on fresh replays of each chain** (two businesses, two services, two
appointments; then read as `anon`):

| candidate | anon SELECT on `services` | anon SELECT on `appointments` | rows visible | tenants visible | verdict |
| --- | --- | --- | --- | --- | --- |
| release (490) | `t` | `t` | 2 services, 2 appointments | **2** | **LEAKS** |
| reconcile (493) | `f` | `f` | `permission denied` | — | CLOSED |
| merged | `f` | `f` | `permission denied` | — | CLOSED |

So the release candidate, if shipped as-is, would expose every tenant's active
services and every tenant's appointment notes — including other customers'
notes — to any anonymous caller holding the publishable key.

The fix is the reconcile-side closure
(`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql`),
which is correct in shape: it drops the permissive policies, revokes anon
per-verb, and moves the public read onto a `SECURITY DEFINER` RPC parameterised
by the business being booked (the same shape `book_appointment_by_slug` already
uses for the write path).

### Is this leak live?

Not exploitable on live **today**, but for an accidental reason. A live anon
read returns:

```
42501  permission denied for function get_current_staff
```

The permissive policy cannot even be evaluated because anon lacks EXECUTE on
`get_current_staff` — the `OR is_active` branch never gets the chance to widen
the result. **That protection is a migration away from disappearing:**
`20260825180000_live_gaps_repair.sql` grants `get_current_staff()` to `anon`.
The convergence apply set is exactly a set of migrations of that kind. Applying
it without the reconcile-side closure first would turn a currently-masked leak
into a live one. This ordering constraint is the single most important thing in
this document.

## Merged candidate

Commit `744555d0` on branch `merge-test` (worktree `/tmp/wt-merge`):
`46f8f73a` + cherry-picked `81395a8b`, `c5fb25f7`.

One conflict: `docs/operations/PRODUCTION_RECONNAISSANCE_2026-10-22.md` exists
only on the release side and the cherry-pick reported modify/delete. Kept the
release version.

**Verified on a fresh `postgres:15`:**
- chain applies **493/493, 0 failed**
- anon SELECT denied on both tables; the leak test that measures 2 tenants on
  the release candidate measures *permission denied* here
- CL-49 closure applied: `create_invoice` carries the
  `COALESCE(p_business_id, ...)` guard (`still_has_raw_guard = 0`)
- convergence preflight present; reconnaissance doc present

- **full local gate matrix: 30 PASS / 0 FAIL / 0 BLOCKED**; unit suite
  **1659 passed**; migrations apply gate PASS (evidence in
  `.artifacts/local-ci/`)

## Commits on the merged candidate

| SHA | what |
| --- | --- |
| `744555d0` | merge release's convergence preflight + recon doc onto reconcile |
| `6692afb3` | union the booking + account-deletion closures into the security repair set |
| `1bf963a8` | privilege separation plan + empirical leak proof |
| `9ba749da` | port the exit-2 (inconclusive vs drift) verifier fix |

## The convergence plan is stale and must not be applied

While making the booking closure a *required* member of any approved set, the
validator was run against the committed `convergence_plan.approved.json` and
**refused it**, naming six omitted repairs:

```
zz…_function_privilege_closure.sql
zz…_payment_entitlement_schema_closure.sql
zz…_create_audit_event_not_null_closure.sql
zz…_public_booking_tenant_isolation.sql            (required as of 6692afb3)
zz…_account_deletion_cron_auth_rpc_closure.sql     (required as of 6692afb3)
20261022090000_account_deletion_scheduler_auth_repair.sql  (required as of 6692afb3)
```

The first three were already missing **before** this session's change, so the
committed plan would never have passed its own validator — the apply set was
stale regardless. Regenerating it needs a live drift report, which needs
owner-approved read access.

## The ordering hazard, proven

Both candidates replayed from scratch on `postgres:15`, then
`GRANT EXECUTE ON FUNCTION public.get_current_staff() TO anon` applied (what
`20260825180000_live_gaps_repair.sql` does at line 38 — verified by reading the
file, not inferred):

| candidate | read as `anon` | result |
| --- | --- | --- |
| release (490) | `count(*) FROM services` | **2** |
| | `count(*) FROM appointments` | **2** |
| | `count(DISTINCT business_id) FROM services` | **2 tenants** |
| merged | `count(*) FROM services` | `ERROR: permission denied for table services` |

So the release candidate leaks two tenants' services and appointment notes to
anon once the grant lands, and the merged candidate does not. The difference is
whether one file is in the set — which is why it is now a required member.

## Still open

- The merged candidate is **local only**. No push (repo policy).
- Commit-level provenance of the live bundle (CL-11/CL-17) is unverified — the
  recorded hash equality does not reproduce. See the closure ledger.
- The three genuine production blockers are unchanged: live DB convergence
  (needs owner-approved DB access), edge-function redeploy
  (`SUPABASE_ACCESS_TOKEN`), and the account-level GitHub Actions runner
  outage.
