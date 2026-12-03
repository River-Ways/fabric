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
| Business switching | scoping derives from `get_current_staff()` keyed on `auth.uid()`; `user_workspace_selections` is presentation state, but staff tenant binding must also be immutable | `useWorkspaceSelection`, `BusinessContext` | production gap open; proposed identity trigger awaits migration |
| Suspension / deactivation | `deactivate_staff`, `offboard_staff` set both flags | `AuthContext` `deactivated` state → `App.tsx` gate | fixed and tested |
| Reactivation | `reactivate_staff` sets both flags | — | source-reviewed |
| Session revocation | sign-out + revoke-all | `AuthContext` | verified working (session-lifecycle gate) |
| Offboarding data continuity | `offboard_staff` reassigns owned records within the business, preserves history | — | source-reviewed |

Tenant policies generally derive `business_id` from `auth.uid()` via
`get_current_staff()` / `get_current_membership()`; the client-sent
`business_id` is presentation state only. However, a read-only production review
found that authenticated users have table-level UPDATE on `staff`, including
`business_id` and `user_id`. The `staff_self_update` policy checks only
`user_id = auth.uid()`; the existing role-immutability trigger does not protect
the tenant or auth-identity columns. Therefore this server-authority principle is
**not yet sufficient to certify tenant isolation**. The PR adds
`staff_identity_immutability` plus a negative authenticated-update regression
test; this migration is not applied to production.

### Blocked (P0-4)

- Live sign-in, invitation delivery/expiry/replay, and email-provider behaviour
  need a configured Supabase Auth project and mailbox — **BLOCKED**. Owner action:
  provide a staging Supabase project or run the journeys against staging.
- Session revocation end-to-end (does an existing JWT stop working after
  offboarding before expiry?) needs a live project — **BLOCKED**.

## P0-3 residuals — tenant isolation beyond direct `business_id`

- **Staff membership tenant binding is mutable in current production.** The
  authenticated self-update grant allows writes to `staff.business_id` and
  `staff.user_id`; the RLS self-update predicate does not freeze either field.
  The proposed `20261203200000_staff_tenant_identity_immutability.sql` trigger
  blocks changes to `id`, `business_id`, and `user_id`. It must be applied and
  independently tested before tenant isolation can be certified.

- **Export authorization does not enforce a role-wise export permission.**
  `supabase/functions/export-business-data/index.ts` authorizes on membership only
  (`staff.business_id` present, ignoring the `role` it selects), while the
  `data_exports` SELECT policy treats `owner`/`admin` as privileged and
  `src/pages/DataExport.tsx` gates on `staff.business_id` alone. Any member —
  including a deactivated-then-reactivated, or a plain `staff` role — can create a
  full-business JSONL export. The only server-side permission RPC is
  `can_access_module(business_id, module)`, which is plan/tier based and carries no
  per-role export gate. **Confirmed missing**; deferred because adding one means
  defining the authoritative server-side role→permission model first (see below),
  not inventing a parallel check.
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

## P0-5 — Production release truth

| Item | Evidence | Status |
| --- | --- | --- |
| Default branch | `main` @ `59305f8e` | verified (read-only) |
| PR #479 | open, head `feat/all-user-experience-coverage`, base `main` | verified (read-only) |
| PR #481 | open draft, head `openhands/reports-scope-verify` → `ded137b1`, base `feat/all-user-experience-coverage` | verified (read-only) |
| Repo migration chain | applies 445/445 cleanly locally | verified (local) |
| Cloudflare Worker name/route (from `wrangler.json`): `avenize`, routes `avenize.com` + `app.avenize.com`, assets `./dist`, `compatibility_date 2026-09-17` | repo config only | partial |
| `avenize.com` reachable | HTTP/2 200, Cloudflare, `cf-cache-status: HIT`, HSTS + CSP + COOP/CORP present | verified (read-only, 2026-10-14) |
| `app.avenize.com` reachable | HTTP/2 307 → `/app`, `server: cloudflare` | verified (read-only, 2026-10-14) |
| Served production asset identity | live `/app` HTML references `assets/index-CNSjG6rw.js`; a local build of the review branch produces `assets/index-Bl0Xc-Ge.js` — **different bundle**, so production is not serving the review branch | verified (read-only) |
| Active Worker deployment version and the commit/build it was produced from | `CLOUDFLARE_API_TOKEN` absent; `wrangler versions list` needs auth | blocked |
| Cloudflare Git-integration build for Worker `fabric`, commit `2b3d1d0b` | ❌ **Deployment failed** (PR #481 bot comment, 2026-10-14 12:25 UTC) | verified (read-only) |
| Supabase project/environment identity and applied migration head | `SUPABASE_ACCESS_TOKEN` / service key absent | blocked |
| Deployed Edge Function versions; scheduled/background jobs | needs project access | blocked |
| Authenticated production smoke (sign-in, business switch, reports scope, permitted/denied) | needs credentials + a non-destructive lane | blocked |

Per the instructions the production lane is GitHub → Cloudflare Worker serving
`dist/` → Supabase; Vercel is not treated as the production path. No destructive
RLS suites were run against any live target.

## Verification commands run (local)

`bash scripts/verify-local-ci.sh --with-db` — full gate suite, evidence at
`.artifacts/local-ci-p04-final3`: **PASS — every executed gate passed, no blocked
entries.** This includes the edge-function gate (21/21 deno tests), governance
contracts, migrations apply, and every database suite including the new
`db:25_staff_active_flag_consistency`.

Negative control for the P0-4 fix, run against the pre-fix schema:

```
psql -v ON_ERROR_STOP=1 -f tests/database/25_staff_active_flag_consistency.sql
ERROR:  TEST FAIL: INSERT left active=f is_active=t (must both be false)   (exit 3)
```

After applying `zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql`, all
five groups pass.

## Owner actions to unblock P0-5

1. Cloudflare: provide read access (or the dashboard export) for the Worker name,
   active deployment ID/version, and the commit/build it was produced from.
2. Supabase: provide the production project reference and applied-migration head,
   or read access, so the deployed migration head can be diffed against the repo
   chain.
3. A reachable production/staging host URL for read-only smoke checks, plus a
   least-privilege test account per role for the permitted/denied journeys.
   Do not paste service-role keys, passwords, or recovery codes into the conversation.
