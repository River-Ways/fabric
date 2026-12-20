# Review package — appraisal integrity

Status: **for independent review. Not merged. Not deployed. No production
migration applied.** `main` is unchanged at `ee85366`.

| | |
| --- | --- |
| Base | `ee85366` (`origin/main`) |
| Branch | `review/appraisal-integrity` |
| Commits | `c96a6a5` — record + authorisation repair<br>`eb4107f` — lifecycle, immutability, audited corrections<br>`308db95` — this review package<br>`1fa5c23` — the appraisal case added to the Excellence Constitution as a worked example of the Journey Rule |
| Scope | one capability (appraisals), its write path, its authorization, its history |
| Not in scope | UI for the lifecycle, evidence collection, 360 input, AI assistance |

## 1. What to read, in order

1. `supabase/migrations/20261219090000_performance_review_subject_integrity.sql`
   — derives the duplicated facts from the subject.
2. `supabase/migrations/20261219090100_performance_review_authorization.sql`
   — replaces the three inherited policies.
3. `supabase/migrations/20261219090200_performance_review_lifecycle_and_history.sql`
   — the state machine, the immutability guard, the correction ledger.
4. `tests/database/45_performance_review_integrity.sql` — write path + policy.
5. `tests/database/46_performance_review_lifecycle.sql` — lifecycle + history.
6. `src/lib/appraisalLifecycle.ts` — the pure action matrix the screen uses.
7. `src/components/AppraisalLifecycle.tsx` — the actions and the history panel.
8. `src/pages/Appraisals.tsx` — the page that renders it.

The design rationale is in `docs/domains/PEOPLE_PERFORMANCE_AND_DEVELOPMENT.md`.

## 2. The defect being repaired

`performance_reviews` carries two shapes. `023` created the lifecycle model with
`business_id` and `reviewee_id NOT NULL`; `032` re-declared a flat model with
`CREATE TABLE IF NOT EXISTS`, a silent no-op. `Appraisals.tsx` sent only
`staff_id`.

Measured before the fix, on `postgres:15` after `023 → 032 →
20261008200500`: `null value in column "business_id" ... violates not-null
constraint`. Every "Add review" wrote nothing.

Three policy defects were measured the same way, by dumping `pg_policies`:

| Policy | Defect | Measured |
| --- | --- | --- |
| `Staff access own performance` | declared `FOR ALL` | the subject rewrote their own rating (1 row) |
| `Reviews manage` | owner/manager only | an `admin` could not create an appraisal |
| `Reviews view` | `A AND B OR C`, so the reviewee branch was outside the tenant scope | a foreign tenant could inject a row into a user's view |

## 3. The control matrix, with evidence

Each row names the assertion that proves it. The quoted string is the
`RAISE NOTICE 'PASS: …'` message the suite prints.

| Control | Requirement | Assertion | Result |
| --- | --- | --- | --- |
| Cross-business reads | a foreign tenant sees no review | `a foreign user sees no appraisals` | PASS |
| Cross-business writes | attribution to another business is refused | `cross-tenant appraisal attribution is refused` | PASS |
| Subject read-only | the subject reads but cannot alter | `the subject reads but cannot rewrite their appraisal` | PASS |
| Owner/admin/manager | match the intended role policy | `an HR admin can create an appraisal` | PASS |
| Distinct authorisation | create / edit / submit / sign-off / acknowledge differ | tests 1–6 of `46_…` | PASS |
| Concurrency | duplicate cycles rejected by the database | `duplicate cycles are rejected by the database` | PASS |
| Immutability | a finalised review cannot be rewritten | `a completed review cannot be rewritten through the table` | PASS |
| Correction audit | actor, time, reason, `{from, to}` recorded | `correction is applied, attributed, reasoned, and the original value survives` | PASS |
| Original recoverable | the pre-correction value survives | same assertion (`from = 4`, `to = 3`) | PASS |
| Acknowledgement ≠ agreement | acknowledging must not imply assent | `acknowledgement with reservations is recorded and the rating is untouched` | PASS |
| History confidentiality | subject reads, foreign tenant does not | `correction history is visible to the subject and denied to a foreign tenant` | PASS |
| History append-only | clients cannot fabricate or erase entries | `correction history is append-only for clients` | PASS |

Totals: `45_…` 9 assertions, `46_…` 13 assertions, all passing.

### The five authorisations, stated once

| Operation | Who | Where enforced |
| --- | --- | --- |
| create | owner / admin / manager | `Reviews manage` INSERT policy |
| edit a draft | owner / admin / manager | `Reviews manage` UPDATE policy; the finalised guard blocks completed/cancelled |
| submit | subject (opens `self_review`, once) or reviewer/manager (`manager_review`) | `submit_performance_review` |
| sign off | reviewer or manager, from `manager_review`/`calibration`, once | `sign_off_performance_review` |
| acknowledge | subject only | `acknowledge_performance_review` |
| correct a finalised review | owner / admin, reason ≥ 10 chars | `correct_performance_review` |

## 4. Migration behaviour

### Fresh database

The three files apply in filename order after the dependency chain. Verified on
`postgres:15` with `ci_shim → 001 → 002 → 024 → 023 → 032 →
20261008200500`, then the three appraisal files: all apply with
`ON_ERROR_STOP=1`.

`024` must precede `023` in that subset only because `023` references
`staff.job_title`; in the shipped chain the order is already correct.

### Existing database holding the original lifecycle schema

That is the subset above — `023` created the lifecycle columns, `032` no-opped,
`20261008200500` reconciled the flat columns. This is the shape the repair was
measured against.

### Idempotency

All three files were applied a second time, with `ON_ERROR_STOP=1`, exit 0. They
use `ADD COLUMN IF NOT EXISTS`, `CREATE OR REPLACE`, `DROP TRIGGER IF EXISTS`,
`DROP POLICY IF EXISTS`, `CREATE TABLE IF NOT EXISTS`, and a guarded constraint
add.

### Ordering and rollback

- The files are timestamped `20261219090000`–`090200`, after every existing
  migration. Nothing later in the chain re-declares `performance_reviews`
  policies or triggers, so the definitions hold. Verified by enumerating every
  `CREATE POLICY … ON performance_reviews` in the repository: exactly three, all
  in `023`/`032`, all replaced here.
- `998_create_all_missing_tables.sql` re-grants table privileges to
  `authenticated` after these files run. It cannot undo a policy, a trigger or a
  constraint, so it does not weaken these controls.
- **Rollback is not automatic.** The migrations are forward-only, as the rest of
  the chain is. To reverse by hand: drop the four RPCs, drop
  `performance_review_corrections`, drop the two triggers, drop
  `acknowledgement_state` / `corrected_at` / `corrected_by`, restore the three
  policies from `023`/`032`, and drop the unique index. Reversing would not
  restore rows already corrected — the ledger is the only record of them, so a
  rollback that drops the table loses that history. This is stated rather than
  scripted because a data-destroying down-migration should be a deliberate act.

## 5. Negative controls (run, not asserted)

| Control | What was reverted | Observed |
| --- | --- | --- |
| Immutability guard | dropped `performance_reviews_guard_finalised` | `TEST FAIL: a completed review was rewritten through the table` |
| Duplicate rejection | dropped `uq_performance_reviews_subject_period` | `TEST FAIL: a duplicate appraisal cycle was accepted` |
| Subject-only acknowledgement | replaced `acknowledge_performance_review` with a version accepting any member | `TEST FAIL: a manager acknowledged on the subject's behalf` |
| Write path (earlier) | reverted `business_id` to unwritten | `null value in column "business_id" violates not-null constraint` |
| Self-write policy (earlier) | restored the old `FOR ALL` policy | `TEST FAIL: the appraisee rewrote 1 appraisal row(s)` |

Each control was restored and the suite re-run green before moving on.

## 6. Verification run

| Gate | Result |
| --- | --- |
| `tsc -b --noEmit` | 0 errors |
| `npm run test:unit` | 1390 / 1390 (148 files) |
| `npm run build` | clean |
| `python3 scripts/check_schema_drift.py` | 0 drift (262 tables / 26 RPCs / 5 buckets) |
| `tests/database/45_…` | 9 / 9 |
| `tests/database/46_…` | 13 / 13 |
| migration idempotency | 3 files × 2 passes, exit 0 |
| contract manifest | regenerated, 1213 objects, deterministic |
| design constitution | PASS (hex 590 vs baseline 1175, slop 0) |

Not run for this branch: the full `scripts/verify-local-ci.sh` route and the
complete migration chain. The chain has a documented set of pre-existing
failures unrelated to this work; running the subset above isolates the change
instead of hiding it in that noise.

## 7. Findings — closed and open

### Closed in this branch

1. **`090200` now states its precondition instead of failing halfway.** It
   requires the `023` lifecycle columns and raises
   `performance_reviews is the flat shape; 20261219090200 requires the 023
   lifecycle columns` immediately if they are absent. Verified on a flat-only
   database: one clear error, no partial application. On the lifecycle shape it
   applies twice cleanly. `090000` still tolerates the flat shape; this file
   cannot, because the ledger, the acknowledgement state and the guard are all
   about lifecycle columns.
2. **The page drives the lifecycle.** `src/lib/appraisalLifecycle.ts` decides
   what to offer; `AppraisalLifecycle.tsx` renders it; `Appraisals.tsx` mounts
   it in the expanded review. Submit, sign off, acknowledge and correct are
   reachable from the screen, each calling the governed RPC and showing its
   error when the server refuses.
3. **The subject has a view.** The subject sees the review in the list (RLS
   already allowed it) and now sees the status, the acknowledgement state and
   the correction history, with the acknowledgement control. The employee
   journey no longer depends on a manager reading it out.

### Still open

4. **`review_period` remains free text.** Uniqueness now covers a missing period
   (`coalesce(review_period, 'unstated')`), which prevents duplicate open-ended
   reviews, but two people can still type "Q1 2026" and "q1 2026" for the same
   cycle. A controlled period key is a schema decision, not a patch.
5. **Legacy duplicate rows are not deleted.** If a database already holds
   duplicates, the unique index creation catches `unique_violation` and emits a
   `NOTICE` instead of failing the migration. That is deliberate (never destroy
   recorded reviews silently) but it means the concurrency control is
   conditional on a clean history. Check for the notice on any database that had
   appraisals before this change.
6. **`security.dependency` fails in governance** on three `high` advisories in
   `react-router-dom`. Pre-existing, non-blocking (P2), and no dependency was
   added or changed by this branch.
7. **The suites need the full chain** (`organizations`, `staff.member_kind`,
   `staff.is_active`, `get_current_staff`). They were verified on a subset that
   supplies those; CI applies the full chain, so they run there without shims.
8. **No evidence layer yet.** The review is still a form and a rating. The
   provenance model (FACT / INFERENCE / SELF / HUMAN, `performance_evidence`)
   is specified in the domain doc and not built — which is why this branch makes
   the record trustworthy rather than complete.

## 8. Reproduce

```bash
git checkout review/appraisal-integrity

# unit + types + build
npx tsc -b --noEmit
npm run test:unit
npm run build

# database suites (needs a postgres:15 with the chain applied)
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_performance_review_integrity.sql
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_performance_review_lifecycle.sql
```

Both suites roll back; they create their own fixtures and leave no residue.

## 9. The lifecycle in the product

| Screen element | Source |
| --- | --- |
| status badge, acknowledgement badge, corrected-at | `review.status`, `review.acknowledgement_state`, `review.corrected_at` |
| Submit self-assessment | `submit_performance_review` — offered only to the subject, only while `pending` |
| Send to manager review | `submit_performance_review` — reviewer or manager, from `pending`/`self_review` |
| Sign off | `sign_off_performance_review` — reviewer or manager, from `manager_review`/`calibration` |
| Respond (acknowledge) | `acknowledge_performance_review` — subject only; three states; a reason is required for a reservation or a refusal |
| Correct | `correct_performance_review` — owner/admin, never about themselves, only on a finalised review; sends only the changed fields |
| Correction history | `performance_review_corrections`, read through RLS |

The action matrix is unit-tested (`tests/frontend/lib/appraisalLifecycle.test.ts`,
18 assertions) including the two conflict-of-interest cases: a manager is never
offered `correct`, and an owner who is the subject is never offered it either.

## 10. What this review does not authorise

Merging, deploying, and applying these migrations to production are separate
decisions. Nothing here has been applied to any live database.
