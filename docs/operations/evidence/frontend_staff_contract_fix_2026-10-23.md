# Frontend contract fix: staff.functional_role_id

Date: 2026-10-23. Candidate branch: `reconcile/final-candidate`.
Owner decision applied: **use the existing join-table model**, do not add a column
to production.

## The decision this implements

The owner ruled that the production data-model mismatch should be resolved by
reading functional roles through the existing join tables, rather than by adding
`staff.functional_role_id` to production to satisfy the frontend. That is the
right call, and the evidence below shows it is also the only model that fits.

## Why the join-table model is correct

Three independent findings, each verified read-only against production:

1. **The relationship is many-to-many.** `staff_functional_roles` carries
   `UNIQUE (staff_id, functional_role_id)`:

   ```
   staff_functional_roles_staff_id_functional_role_id_key |
     CREATE UNIQUE INDEX ... USING btree (staff_id, functional_role_id)
   ```

   A single scalar `staff.functional_role_id` cannot represent a staff member
   holding two roles. It would be lossy by construction.

2. **The migration agrees.** `027_functional_roles.sql` itself ends with
   `-- The Shell.tsx will use staff_functional_roles for tool access
   (many-to-many)`. The scalar column was a leftover, not the intended model.

3. **There is nothing to backfill.** Both tables are empty in production:

   ```
   staff_functional_roles rows: 0
   functional_roles rows: 0
   ```

   So the "add the column with a backfill" option would have created a column
   with no data and a second, weaker source of truth for role assignment.

## The actual defect was narrower than it first appeared

An earlier report said `People.tsx` and `StaffProfile.tsx` "have no fallback" and
implied all three paths were broken in the same way. That was imprecise, and I am
correcting it.

- `useToolAccess.ts` **already** implements the join-table model correctly. It
  reads `staff_functional_roles` with an embedded
  `functional_roles (functional_role_tools (tool_key))` join, filters by
  `staff_id`, and is fail-closed on error. The `functional_role_id` it references
  is the column on `staff_functional_roles`, which exists.
- `People.tsx` also reads `functional_role_id` from **assignment rows** in
  `staff_functional_roles`, not from a staff row.
- Nothing anywhere reads `functional_role_id` off a `staff` object. I verified
  this by grep across `src/`: no `staff.functional_role_id` consumer exists.

The single defect was that `functional_role_id` was listed in
`STAFF_DIRECTORY_COLUMNS`, the shared select list for `staff` reads. Because
`AuthContext.tsx`, `People.tsx` and `StaffProfile.tsx` all select through that
constant, one phantom name in one list broke three screens.

## Changes

| File | Change |
|---|---|
| `src/lib/staffColumns.ts` | Remove `functional_role_id` from the staff select list; document why it must not return |
| `supabase/migrations/zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | Remove `functional_role_id` from the column-level `GRANT SELECT ... ON public.staff` |
| `supabase/migrations/027_functional_roles.sql` | Remove the `ALTER TABLE staff ADD COLUMN ... functional_role_id` that caused the divergence |
| `src/lib/staffColumns.test.ts` | New regression guard |

The migration edits matter because the `GRANT` naming a nonexistent column is
what aborted the convergence rehearsal, and the `027` `ALTER` is what made a fresh
install disagree with production in the first place. Removing the `ALTER` removes
the divergence at its source rather than patching its symptoms.

## Verification

**Column contract, with controls** (new list vs production `staff`, 28 columns):

| Control | Result |
|---|---|
| New `STAFF_DIRECTORY_COLUMNS` vs production | **0 missing** - the read succeeds |
| Old list (negative control) | **1 missing** - `functional_role_id`, the read fails |

**The `GRANT` statement, against a production-shaped `staff` table** rebuilt from
the production column snapshot (28 columns, `functional_role_id` absent):

| Control | Result |
|---|---|
| Old `GRANT` (negative control) | **FAILS**: `column "functional_role_id" of relation "staff" does not exist` |
| New `GRANT` (positive control) | **Succeeds**; 23 column grants recorded for `authenticated` |

The negative control reproduces the exact error string from the convergence
rehearsal, which confirms the test is exercising the real failure.

**Regression guard is fail-closed.** Re-adding `functional_role_id` to the list
makes the new test fail; removing it passes. A guard that cannot fail proves
nothing, so this was checked in both directions.

**Typecheck and tests.** `tsc --noEmit` reports no errors. `vitest` on
`staffColumns.test.ts` (5) and `toolAccessPolicy.test.ts` (6): 11 passed.

## RLS and tenant boundaries (verified read-only)

All three role tables have RLS enabled, and their policies are business-scoped:

| Table | RLS | Scope |
|---|---|---|
| `functional_roles` | enabled | `business_id = (select get_current_staff.business_id ...)` |
| `staff_functional_roles` | enabled | `staff_id in (select staff.id from staff where staff.business_id ...)` |
| `functional_role_tools` | enabled | `functional_role_id in (select functional_roles.id ...)` |

The existing `toolAccessPolicy.test.ts` suite already covers the multi-role and
fail-closed behaviour the owner asked about:

- combines multiple functional roles without escaping the plan set
- does not allow a functional role to expand plan entitlements
- returns no tools when roles are assigned but none grant a plan-entitled tool
- fails closed for an assigned role with no tool mappings

`useToolAccess` additionally sets `hasAccess=false` on any query error and never
exposes a prior member's grant during a context switch, so a failed role lookup
cannot silently grant permissions.

## Not done, deliberately

- No production schema change. No column added, no backfill.
- No production write, migration, deployment or merge.
- The `staffColumns.ts` edit is a frontend contract fix only.

## Status

The frontend/data-model mismatch is resolved. CL-12 / CL-53 remain **OPEN, P0**
pending the five convergence prerequisites and passing CI. Paid ads remain
**NO-GO**.
