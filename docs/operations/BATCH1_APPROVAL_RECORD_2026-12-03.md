# Batch 1 approval record — 2026-12-03

> **Superseded for execution.** This record documents why the original combined
> migration was unsafe. The executable, verified artifact is
> `BATCH1A_APPROVAL_RECORD_2026-12-03.md` (beta feedback policy only); the
> analytics half is a proposal in
> `BATCH1B_ANALYTICS_AUTHORIZATION_PROPOSAL_2026-12-03.md`.

**Status: PREPARED, NOT APPLIED.** No production DDL, policy change or write has
been executed. Authorization is required before any of the below runs.

| | |
| --- | --- |
| **Target environment** | Production Supabase project `kgsgqvatyleetyquffya`, database `postgres`, PostgreSQL 17.6 |
| **Affected tables** | `public.beta_feedback` (0 rows), `public.analytics_events` (9,158 rows) |
| **Defect addressed** | `beta_feedback` has RLS enabled and no INSERT policy; every submission is denied |
| **Proposed scope** | **1a only** (see §2) — beta_feedback INSERT policy. `analytics_events` deferred to 1b |
| **Rollback** | §6 — exact, captured from production |

---

## 1. Pre-apply review findings

The review was asked to confirm the migration changes only the intended policy.
It does not, on this database. Five findings, each proven rather than reasoned.

### F1 — The migration cannot apply: `analytics_events.staff_id` is absent (BLOCKING)

`pg_attribute` is authoritative and shows 15 columns on production
`analytics_events`; `staff_id` is not among them. The migration creates
`analytics_events_insert_own_staff_business`, whose expression references
`analytics_events.staff_id`.

`CREATE POLICY` validates column references at creation time. Proven on a
scratch `postgres:15` with a production-shaped table:

```
ERROR:  column "staff_id" does not exist
```

Root cause: `019_reports_analytics.sql` creates the table **with** `staff_id`,
while `037` and `998` create it **without** it — all three use
`CREATE TABLE IF NOT EXISTS`, so whichever ran first fixed the shape. Production
took the `037`/`998` shape. This is the documented "IF NOT EXISTS silently
preserves the wrong shape" class.

### F2 — A failed apply would leave production *worse* (BLOCKING)

`scripts/apply_migrations_live.sh:42` runs
`psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -q -f "$f"` — **without**
`--single-transaction`. Each statement autocommits, so the four `DROP POLICY`
statements at the top of the file commit before the failing `CREATE POLICY`.

Proven on the scratch database:

| | policies on `analytics_events` |
| --- | --- |
| before | 1 (`Analytics events admin only`) |
| after the failed apply | **0** |

RLS stays enabled with zero policies, which denies all non-bypass access. For
`beta_feedback` the same sequence would remove the only SELECT policy, so the
ops team would lose visibility of feedback entirely.

### F3 — The migration was not idempotent (fixed)

A second apply failed with
`policy "beta_feedback_insert_own_staff_business" for table "beta_feedback" already exists`.
After a *partial* failure a retry could not complete. Fixed (§7).

### F4 — The `analytics_events` hardening would not take effect

Production has **five** policies on `analytics_events`. The migration drops only
`Analytics events admin only`; these four remain:

- `Analytics events append` — INSERT, `business_id IN (SELECT business_id FROM get_current_staff())`
- `analytics_events_insert_own` — INSERT, `auth.uid() = user_id`
- `Analytics events view` — SELECT, own business + owner/manager
- `analytics_events_select_own` — SELECT, `auth.uid() = user_id`

Permissive policies combine with **OR** (proven on scratch: a row satisfying only
one of two permissive policies is accepted). So the new INSERT policy requiring
`staff_id = caller` is diluted by `Analytics events append`, which still permits
any member to insert any `staff_id` within their business. The stated intent —
"client-supplied staff IDs are never trusted" — is **not** achieved without also
dropping those four.

### F5 — The migration adds a new client capability (scope expansion)

Production grants `EXECUTE` on `track_analytics_event` to **`service_role` only**
(`anon=false`, `authenticated=false`). The migration revokes from `anon` and
**grants to `authenticated`** — a new capability for browser clients, not a
tightening of an existing one. That belongs in its own reviewed change.

### Also observed (pre-existing, not caused by this work)

Production's `track_analytics_event` body inserts `staff_id` into a table that
lacks the column. Proven without writing, via `EXPLAIN` (plans, does not execute):

```
column "staff_id" of relation "analytics_events" does not exist
```

The function is unreachable by clients today (no grant), so this is latent
rather than an active outage — but it means the function has never worked.

## 2. Proposed scope

### 1a — beta_feedback INSERT policy (recommended, narrowest)

Fixes the P0 defect. **Policy-only**, no schema change, no new capability, no
dependency on the missing column. Exact SQL in §3.

Effect: members can submit feedback for their own business as themselves;
everything else stays denied; SELECT behaviour is unchanged.

### 1b — analytics_events repair (separate review)

Add the missing `staff_id` column (canonical form:
`staff_id UUID REFERENCES staff(id)`), then rewrite the policy set so the
remaining four permissive policies are dropped or reconciled, and decide
separately whether `authenticated` should get `EXECUTE` on
`track_analytics_event`. Touches a 9,158-row table and changes a capability —
not part of Batch 1.

## 3. Policy before / after (scope 1a)

**Before** — `beta_feedback` has exactly one policy:

```
"Beta feedback admin only"  [SELECT]  roles={public}
USING ((business_id IS NULL) OR (EXISTS (
  SELECT 1 FROM get_current_staff() cs
   WHERE cs.business_id = beta_feedback.business_id
     AND cs.role = ANY (ARRAY['owner','admin']))))
```

No INSERT policy exists, and `authenticated` holds table-level `INSERT`, so the
denial comes from RLS, not privileges.

**After** — add exactly one policy, leave the SELECT policy untouched:

```sql
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
CREATE POLICY "beta_feedback_insert_own_staff_business"
  ON public.beta_feedback FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND staff_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = beta_feedback.business_id
         AND cs.id = beta_feedback.staff_id
    )
  );
```

## 4. Test cases and results

Run on a scratch `postgres:15` with a JWT-style `get_current_staff()` stub (the
repo's `ci_shim` pattern). All six behave as specified.

| # | Case | Expected | Observed |
| --- | --- | --- | --- |
| T1 | member inserts own business + own `staff_id` | allowed | `INSERT 0 1` |
| T2 | insert with another business's `business_id` | denied | RLS policy violation |
| T3 | same business, different `staff_id` | denied | RLS policy violation |
| T4 | `anon` insert | denied | `permission denied for table beta_feedback` |
| T5 | owner selects own business | sees the row | 1 row |
| T6 | ordinary staff selects | sees nothing | 0 rows |

Additionally verified on the full migration (both scopes):

| Property | Result |
| --- | --- |
| Aborts before any DROP when a column is missing | exit 3, both policies intact |
| Aborts cleanly when a table itself is absent | exit 3, message names both tables |
| Applies cleanly when dependencies are present | exit 0, 4 policies created |
| Idempotent on re-apply | exit 0, still 4 policies |

## 5. Pre-apply checklist

| Requirement | Status |
| --- | --- |
| Exact migration contents reviewed | Done — findings F1–F5 |
| Dependency review | `get_current_staff()` present; `beta_feedback.business_id`/`staff_id` present; `analytics_events.staff_id` **absent** (F1) |
| Which objects are actually required | 1a requires none of the absent objects |
| Backup | Supabase daily backup; state below captured verbatim |
| Rollback | §6, exact |
| Narrow scope | 1a is one policy |
| Explicit authorization | **Outstanding** |

## 6. Rollback (captured from production, 2026-12-03)

Scope 1a adds one policy, so rollback is one statement:

```sql
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
```

That restores the captured pre-change state exactly:
`beta_feedback` → 1 policy (`Beta feedback admin only`, SELECT), RLS enabled,
0 rows, grants unchanged (`authenticated`: DELETE, INSERT, SELECT, UPDATE).

If 1b is ever applied, its rollback must restore these captured definitions:

```
[analytics_events] Analytics events admin only  [SELECT] roles={public}
  USING ((business_id IS NULL) OR (EXISTS (SELECT 1 FROM get_current_staff() cs
         WHERE cs.business_id = analytics_events.business_id
           AND cs.role = ANY (ARRAY['owner','admin']))))
[analytics_events] Analytics events append  [INSERT] roles={public}
  CHECK (business_id IN (SELECT get_current_staff.business_id FROM get_current_staff()))
[analytics_events] Analytics events view  [SELECT] roles={public}
  USING (business_id IN (SELECT get_current_staff.business_id FROM get_current_staff()
         WHERE get_current_staff.role = ANY (ARRAY['owner','manager'])))
[analytics_events] analytics_events_insert_own  [INSERT] roles={authenticated}
  CHECK ((SELECT auth.uid()) = user_id)
[analytics_events] analytics_events_select_own  [SELECT] roles={authenticated}
  USING ((SELECT auth.uid()) = user_id)
```

## 7. Repo changes made (no production effect)

`supabase/migrations/20261119220000_harden_beta_feedback_analytics_tenant_scope.sql`:

1. **Precondition guard** at the top, before any `DROP`: raises
   `refusing to apply: missing required columns on analytics_events(...)` when a
   column the file depends on is absent. Converts a destructive partial failure
   (F2) into a clean abort with the database untouched.
2. **Idempotent drops** for the four new policy names, so a retry after a partial
   failure can complete (F3).

Both verified on scratch postgres:15: abort path leaves policies intact, happy
path applies, re-apply is clean.

These changes make the migration chain safe to run. They do **not** apply it.

## 8. Open question for the owner

Scope 1a leaves `analytics_events` untouched, so the latent
`track_analytics_event` defect (missing column) stays. That is deliberate —
fixing it is 1b, which changes a capability and touches 9,158 rows.

If the priority is "stop the user-visible failure", 1a is complete on its own.
If the priority is "make analytics ingestion work", 1b is required and should be
reviewed as its own change.
