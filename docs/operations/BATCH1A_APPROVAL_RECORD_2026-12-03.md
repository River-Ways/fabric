# Batch 1a approval record — beta feedback INSERT policy

**Status: APPLIED TO PRODUCTION AND VERIFIED (2026-12-03).**

Applied by `akinsify00511@gmail.com` at 11:07:34 as migration version
`20261203110734`, name `20261203120000_beta_feedback_insert_policy`. The applied
statement text was compared against the committed file and is identical
(ignoring comments and whitespace; 1178 normalised characters each). No further
apply was performed — re-running would only add a duplicate history row.

| | |
| --- | --- |
| **Change** | One policy on `public.beta_feedback` |
| **Migration** | `supabase/migrations/20261203120000_beta_feedback_insert_policy.sql` |
| **Target** | Production `kgsgqvatyleetyquffya`, PostgreSQL 17.6 |
| **Scope excluded** | `analytics_events`, `track_analytics_event` — separate change (1b) |
| **Data touched** | None. Policy-only; `beta_feedback` still holds 0 rows |

## 1. Why this is the first change

Production `beta_feedback`: RLS enabled, **0 rows**, exactly one policy
(`Beta feedback admin only`, SELECT), and `authenticated` holds table-level
`INSERT`. The denial therefore comes from RLS having no INSERT policy, not from
a missing privilege — confirmed from `pg_policies` and
`information_schema.role_table_grants`.

Every feedback submission fails today. This is the smallest change that fixes
it.

## 2. Exact SQL

```sql
DROP POLICY IF EXISTS "Beta feedback insertable" ON public.beta_feedback;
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

Plus a verification block in the same file that fails the transaction unless:
the INSERT policy exists, the SELECT policy `Beta feedback admin only` still
exists, and there is exactly one INSERT policy.

The first `DROP` targets a legacy permissive INSERT policy that production does
not have (no-op there). It is included because leaving such a policy in place
would OR with the new one and defeat the intent.

## 3. SELECT policy unchanged — proof

Captured `pg_policies` before and after applying to a production-shaped
scratch database, then diffed:

```
before: Beta feedback admin only [SELECT] :: ((business_id IS NULL) OR (EXISTS ( ...
after:  Beta feedback admin only [SELECT] :: ((business_id IS NULL) OR (EXISTS ( ...
diff → IDENTICAL
```

The migration never references that policy except to assert it still exists.

## 4. Behavioural verification

Production-shaped fixture (`beta_feedback` with RLS on and only the SELECT
policy), JWT-style `get_current_staff()` stub, applied with
`--single-transaction`.

| # | Case | Expected | Observed |
| --- | --- | --- | --- |
| T1 | member inserts own business + own `staff_id` | allowed | `INSERT 0 1` |
| T2 | insert into another business | denied | RLS violation |
| T3 | same business, different `staff_id` | denied | RLS violation |
| T4 | `anon` insert | denied | `permission denied for table beta_feedback` |
| T5 | `NULL` `business_id` | denied | RLS violation |
| T6 | `NULL` `staff_id` | denied | RLS violation |
| T7 | owner selects own business | 1 row | 1 |
| T8 | ordinary staff selects | 0 rows | 0 |

T5/T6 matter because the policy requires both columns to be non-null; without
that clause a member could insert an unattributed row.

## 5. Transactional application — proof

Applied with `psql -v ON_ERROR_STOP=1 --single-transaction`. To prove atomicity,
the same file was re-run with `select 1/0;` appended:

```
failing apply exit=3
ERROR: division by zero
policies after the failed apply: 1   (unchanged — nothing committed)
```

Without `--single-transaction` the same failure would leave the `DROP`
committed and the `CREATE` absent — the failure mode found in the combined
migration. Re-running the real file twice also returns exit 0 both times, so it
is idempotent.

## 6. Apply command

```bash
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction \
  -f supabase/migrations/20261203120000_beta_feedback_insert_policy.sql
```

Post-apply check (expected: 2 policies, one INSERT and one SELECT):

```sql
SELECT policyname, cmd FROM pg_policies
 WHERE schemaname='public' AND tablename='beta_feedback' ORDER BY 1;
```

Then submit one piece of feedback through the UI and confirm the row lands with
the submitter's `business_id` and `staff_id`.

## 7. Exact rollback

```sql
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
```

Verified on the fixture: after rollback the `pg_policies` output is
byte-identical to the captured pre-change state (1 policy, SELECT only). No
data is involved, so rollback is safe at any time.

## 8. Residual risk

| Risk | Assessment |
| --- | --- |
| Policy too permissive | Requires caller's `get_current_staff()` row to match both `business_id` and `staff_id`; T2/T3/T5/T6 deny the alternatives |
| Policy too strict | A member with a valid staff row in their business can submit; that is the intended set |
| Read behaviour altered | Proven unchanged (§3) |
| Partial application | Ruled out by `--single-transaction` (§5) |
| `get_current_staff()` absent | Present in production and used by the existing SELECT policy |

## 9. Authorization

Not applied. One approval of the §6 command authorizes 1a and nothing else —
not 1b, not Batch 2.

---

## 10. Production execution and verification (2026-12-03)

### Execution

| | |
| --- | --- |
| Version recorded | `20261203110734` |
| Name recorded | `20261203120000_beta_feedback_insert_policy` |
| Applied by | `akinsify00511@gmail.com` |
| Applied SQL vs committed file | identical (1178 normalised chars each) |
| Re-applied by this session | **no** — would duplicate the history row for no change |

### Post-apply policy state

```
Beta feedback admin only [SELECT] roles={public}
  USING: ((business_id IS NULL) OR (EXISTS ( SELECT 1 FROM get_current_staff() cs
         WHERE cs.business_id = beta_feedback.business_id
           AND cs.role = ANY (ARRAY['owner','admin']))))

beta_feedback_insert_own_staff_business [INSERT] roles={authenticated}
  CHECK: ((business_id IS NOT NULL) AND (staff_id IS NOT NULL) AND (EXISTS (
         SELECT 1 FROM get_current_staff() cs
          WHERE cs.business_id = beta_feedback.business_id
            AND cs.id = beta_feedback.staff_id)))
```

The SELECT policy's `USING` expression is unchanged from the pre-apply capture.

### Behavioural verification against production

Executed as the real `authenticated` role with a real user's JWT subject, each
statement inside a savepoint that was rolled back. **No test row persisted**
(`beta_feedback` row count 0 before and after).

| # | Case | Expected | Observed |
| --- | --- | --- | --- |
| T1 | own business + own `staff_id` | allowed | ALLOWED |
| T2 | another business | denied | RLS violation |
| T4 | `NULL` `business_id` | denied | RLS violation |
| T5 | `NULL` `staff_id` | denied | RLS violation |
| T6 | authenticated SELECT | permitted | 0 rows, no error |
| T7 | `anon` insert | denied | `permission denied for table beta_feedback` |

`auth.uid()` resolved correctly inside the role context, so the policy was
evaluated against a genuine identity rather than a null.

**T3 (same business, a different `staff_id`) could not be exercised on live
data:** no business currently has two staff rows. It is covered on the
production-shaped fixture, where it denies, and the live policy expression
requires `cs.id = beta_feedback.staff_id`, so the same denial applies by
construction. Recorded as a gap in live coverage, not as a pass.

### Rollback readiness

```sql
DROP POLICY IF EXISTS "beta_feedback_insert_own_staff_business" ON public.beta_feedback;
```

Verified on the fixture to restore the byte-identical pre-change state. Safe at
any time: no data is involved.

---

## 11. User-journey evidence (2026-12-03, follow-up)

### The component payload matches the policy

`src/components/BetaFeedbackButton.tsx` inserts:

```ts
{ business_id: staff?.business_id, staff_id: staff?.id, route, description,
  user_agent, console_errors, app_version }
```

Both `business_id` and `staff_id` are supplied, which is exactly what the applied
policy requires (`business_id IS NOT NULL AND staff_id IS NOT NULL AND cs.id = staff_id`).

The **real** payload — all seven columns, not a simplified probe — was submitted
against production as an authenticated user inside a rolled-back savepoint:

```
[PASS] real component payload accepted -> (id 134c67e3-…, created_at 11:40:28Z)
beta_feedback rows after rollback: 0
```

### Browser-level journey: BLOCKED, not skipped

The click-through could not be performed in this environment:

- no test-account credentials are available (`E2E_EMAIL`, `E2E_PASSWORD`,
  `TEST_USER_EMAIL` all unset);
- creating a production user or a real feedback row would be a production data
  change that is not authorized.

What is therefore proven: the exact payload the button sends is accepted for the
caller's own business and staff row, rejected for another business, rejected for
`NULL` business/staff, and rejected for `anon` — and nothing was persisted by the
probes.

What is **not** proven: the rendered UI path (button opens, submits, shows
success, and the row is visible to an owner/admin). That requires a real
authenticated session.

### Residue

```
beta_feedback where description like 'verify-1a%' -> 0 rows
beta_feedback total                              -> 0 rows
```

No residue; nothing to remove.
