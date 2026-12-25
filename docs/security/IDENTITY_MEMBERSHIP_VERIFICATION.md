# Identity, Membership, and Release Verification — Issue #480 (P0-4, P0-5)

Companion to `REPORTS_SCOPE_VERIFICATION.md`. This file records the P0-4
identity/membership review, the P0-3 residuals, and the P0-5 production-truth
evidence table. Statuses are one of: verified working, fixed and tested,
partial, confirmed missing, blocked, not yet verified.

## P0-4 — Identity and membership lifecycle

### Confirmed defect: staff active-flag drift (fixed and tested)

The `staff` table carries two columns for one fact — `active` (created by
`002`) and `is_active` (backfilled by `20261008202000_staff_active_identity_repair.sql`).
That repair made `get_current_staff()` — the helper behind every tenant RLS
policy — require **both** flags not to be false, and added
`trg_staff_active_flag_sync` to keep them equal. Two holes remained.

1. **The sync trigger fired `BEFORE UPDATE` only.** A staff row inserted with one
   flag false and the other left at its `true` default stayed divergent. The
   reader using the fail-open expression then reported the disabled member as
   active.
2. **`get_current_membership()` still used `COALESCE(is_active,active,true)`** —
   the exact expression the repair migration replaced in `get_current_staff()`
   because it returns TRUE when `is_active = true` even though `active = false`.
   It is the function the client identity path calls (`src/lib/AuthContext.tsx`),
   so a drifted row resolved as an active member.

Measured on the pre-fix schema, with a row written `active=false, is_active=true`:

```
get_current_staff rows (fail-closed expect 0) | 0
get_current_membership is_active (fail-open)  | t
```

Sixteen SECURITY DEFINER functions used the same fail-open `COALESCE(is_active,active,true)`
pattern, including `offboard_staff`, `deactivate_staff`, `get_effective_business_entitlement`
and `create_subsidiary`. RLS policies on `workflows`, `services`,
`sarah_action_runs`, `sarah_action_approvals` and `sarah_specialist_runs` read a
single flag directly (`s.is_active = true` or `s.active = true`) and therefore
disagreed with `get_current_staff()` about the same person.

Fix (`zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql`):
- the sync trigger now fires `BEFORE INSERT OR UPDATE` and reconciles the flags;
  a deactivation through either column is honoured (the security-relevant
  direction — deactivation is never silently reverted);
- `get_current_membership()` is fail-closed on both flags, signature unchanged so
  the client still receives a row and can still distinguish a deactivated member
  from a non-member.

Because the trigger keeps the flags equal, the fail-open `COALESCE` in the other
fifteen functions can no longer observe a divergent pair; `get_current_membership()`
is additionally hardened in its own right.

Regression tests:
- `tests/database/25_staff_active_flag_consistency.sql` — five groups, wired into
  `scripts/verify-local-ci.sh`. Negative control fails pre-fix with
  `TEST FAIL: INSERT left active=f is_active=t` (exit 3) and passes post-fix.
- `tests/database/26_staff_active_flag_migration_reconcile.sql` — four groups,
  wired into `scripts/verify-local-ci.sh`. Seeds the pre-migration state (divergent
  rows written with the trigger disabled), proves the drift is real and that the
  vulnerable fail-open read reports a deactivated row as active, then re-executes
  the **actual migration file** via `\ir` and proves it reconciles every pattern.
  Negative control (reconciliation block removed from the migration) fails with
  `TEST FAIL: row df000000-…-0001 not reconciled (active=f, is_active=t, expected f)`
  (exit 3); restored, all four groups pass.

### Migration-time reconciliation (added after review)

The earlier `20261008202000` backfilled `is_active = active` **once**, and its sync
trigger fired `BEFORE UPDATE` only. Between that migration and this closure, an
INSERT could still leave the flags divergent, and the new trigger cannot repair a
row that is already bad. The closure migration therefore now runs a set-based
reconciliation **before** the trigger is (re)created:

```
UPDATE public.staff
   SET active    = COALESCE(active, true) AND COALESCE(is_active, true),
       is_active = COALESCE(active, true) AND COALESCE(is_active, true)
 WHERE active IS DISTINCT FROM is_active;
```

Documented rule: both flags take `COALESCE(active,true) AND COALESCE(is_active,true)`
— the **exact predicate `get_current_staff()` already uses** to decide access. Using
that predicate means reconciliation never changes an authorization decision the
helper makes; it only makes the two stored columns agree with it. Deactivation is
authoritative (either flag explicitly false → both false); a legacy all-NULL pair is
already non-divergent and is left untouched, still reading as active under the same
COALESCE default; new rows cannot introduce NULLs because the INSERT trigger
normalises them. The migration asserts no divergent pair remains and raises
otherwise, so a silent regression fails the migration rather than the next request.

### Lifecycle matrix (source review; live checks blocked)

| Transition | Server authority | Client surface | Status |
| --- | --- | --- | --- |
| Invitation creation | `create_invite` (role/business guarded) | People / invite UI | source-reviewed |
| Invitation acceptance | invite token entrypoint inserts staff with the invite's role, membership guarded | accept-invite route | source-reviewed |
| First business / bootstrap | bootstrap RPC creates the owner staff row | `OnboardingGate` | source-reviewed |
| Role change | `set_member_kind` / role update, owner/admin guarded | People | source-reviewed |
| Business switching | scoping always derives from `get_current_staff()` keyed on `auth.uid()`; `user_workspace_selections` is presentation state | `useWorkspaceSelection`, `BusinessContext` | verified working (server-authoritative) |
| Suspension / deactivation | `deactivate_staff`, `offboard_staff` set both flags | `AuthContext` `deactivated` state → `App.tsx` gate | fixed and tested |
| Reactivation | `reactivate_staff` sets both flags | — | source-reviewed |
| Session revocation | sign-out + revoke-all | `AuthContext` | verified working (session-lifecycle gate) |
| Offboarding data continuity | `offboard_staff` reassigns owned records within the business, preserves history | — | source-reviewed |

Server-authority principle confirmed: no row-level scoping trusts a client-sent
`business_id`. Every tenant policy and helper resolves the caller's business from
`auth.uid()` via `get_current_staff()` / `get_current_membership()`. The client
`business_id` is presentation state only.

### Blocked (P0-4)

- Live sign-in, invitation delivery/expiry/replay, and email-provider behaviour
  need a configured Supabase Auth project and mailbox — **BLOCKED**. Owner action:
  provide a staging Supabase project or run the journeys against staging.
- Session revocation end-to-end (does an existing JWT stop working after
  offboarding before expiry?) needs a live project — **BLOCKED**.

## P0-3 residuals — tenant isolation beyond direct `business_id`

- **Export authorization — fixed and tested.** The export authority closure
  `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` adds a private
  `export_authority_for_user` resolver plus caller-scoped
  `can_export_business_data` and `can_export_scoped_data` wrappers. Full business
  exports are owner/admin only; scoped exports are owner/admin/manager. The
  service-role Edge Function resolves the caller JWT first, checks membership in
  the explicitly requested business, then calls `can_export_business_data`
  before any service-role reads. Table enumeration and `data_exports` insert /
  update policies also enforce the role gate. `tests/database/30_export_authorization.sql`
  covers owner, admin, staff, team_lead, manager, inactive owner, cross-business
  owner, multi-business roles and the private resolver. A follow-up migration removes an arbitrary `LIMIT 1` from the
  resolver so multi-business users are evaluated against the requested business,
  not whichever membership happens to be returned first. **Fixed — CI replay
  pending for the follow-up migration.**
- **Client-only permission model.** `src/lib/permissions.ts` holds a role→module→permission
  matrix (`canExport`, `canApprove`, …) used nowhere on the server. Its values
  differ from what the server enforces (e.g. it grants `export` on reports to
  `team_lead`, which has no server counterpart). **Confirmed missing** server-side.
- **Parent-FK tenancy** (tables with no `business_id`, scoped only through a parent
  row) is invisible to the RLS invariant added in the P0-3 closure and was not
  swept. **Not yet verified.**
- **RPC / edge-function / scheduled-job cross-tenant probes** on a live fixture
  remain unrun. **Blocked** on a safe staging environment.
- `recognition` (read by `CompanyWall.tsx`) and `business_health_scores` were the
  two tables missing RLS; closed in the P0-3 migration with the invariant guard.

## P0-5 — Production release truth (updated 2026-12-25)

The current primary web project is Vercel project `fabric`, with custom domains
`avenize.com` and `app.avenize.com`. Its latest inspected deployment is a
**READY preview**, not a production deployment: branch
`fix/brand-v4-vercel-primary`, commit `be6cfc7eb1f8f957b58b848217c883c03a6636e3`,
target `null`. The Vercel project has `VITE_SUPABASE_URL` and
`VITE_SUPABASE_ANON_KEY` configured separately for Preview (staging) and
Production; values were not decrypted or copied into this report. Preview SSO
protection remains enabled for all non-custom domains. The production bundle,
authenticated customer journeys and Cloudflare edge challenge are not yet
independently verified. No production deployment, DNS change or database
migration was performed in this review.



| Item | Evidence | Status |
| --- | --- | --- |
| Primary web project | Vercel project `fabric`; custom domains `avenize.com` and `app.avenize.com` are attached to it | verified (read-only, 2026-12-25) |
| Latest inspected Vercel deployment | Preview READY; branch `fix/brand-v4-vercel-primary`, commit `be6cfc7eb1f8f957b58b848217c883c03a6636e3`; deployment target is `null`, not Production | verified (read-only, 2026-12-25) |
| Supabase client build variables | `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` exist separately for Preview and Production; values were not decrypted or copied | configured; value correctness pending |
| Preview protection | Vercel SSO protection is `all_except_custom_domains`; preview deployments remain protected | verified (read-only, 2026-12-25) |
| Production bundle and authenticated smoke | Served bundle, login, signup, recovery, business creation and role journeys have not been independently verified; Cloudflare edge challenge remains an external access blocker | blocked |
| Secondary Vercel project | `fabric-live` has a failed deployment and no production custom domains; it is not the project currently holding the Avenize custom domains | verified (read-only, 2026-12-25) |
| Cloudflare fallback | Retained as a controlled fallback; current worker build/version and preview route have not been independently certified | partial |
| Supabase production identity and applied migration head | Not inspected in this review; production DB access was not used | blocked |
| Deployed Edge Function versions and scheduled jobs | Not inspected against the production project | blocked |
| Ads Gate payment proof | No authorized sandbox payment lifecycle with matching persisted payment, entitlement and revenue-attribution records has been independently confirmed | blocked |
| Production release authorization | No production promotion, database migration, DNS change, secret change or security-policy relaxation was performed | not authorized / not performed |


## Historical verification evidence (not current release certification)

The local run `bash scripts/verify-local-ci.sh --with-db` at
`.artifacts/local-ci-p04-final3` was recorded before the December 2026 migration
and deployment work. It reported the P0-4 staff-active-flag and export suites
passing at that point. It does **not** certify the current branch or production.
Current migration replay and cross-module journey regressions are being
revalidated in separate review branches; production release remains blocked.

Negative control for the P0-4 fix, run against the pre-fix schema:

```
psql -v ON_ERROR_STOP=1 -f tests/database/25_staff_active_flag_consistency.sql
ERROR:  TEST FAIL: INSERT left active=f is_active=t (must both be false)   (exit 3)
```

After applying `zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql`, all
five staff-active-flag groups passed in that historical run.

## Owner actions to unblock P0-5

1. Provide a read-only way to inspect the Vercel production deployment's served
   bundle and commit identity. Keep preview SSO protection enabled.
2. Provide the production Supabase project reference and applied-migration head
   through read-only project access; do not share service-role keys.
3. Authorize a non-production test business and least-privilege owner/admin/
   manager/staff accounts for end-to-end authentication, entitlement and role
   checks. Use Paystack sandbox only; do not initiate a real payment.
4. If Cloudflare remains the fallback, provide read-only worker/version and edge
   challenge evidence. No WAF, DNS or access-policy changes without approval.
