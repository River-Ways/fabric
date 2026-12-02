# PRODUCTION CONTRACT DEFECT CLOSEOUT — 2026-12-02

**Baseline:** `docs/agent-repo-map-and-blast-radius` @ `3bd401a`
**Mode:** read-only investigation against live; one frontend fix committed; no
production DDL, DML, migration or deployment.
**Predecessors:** `LIVE_DATABASE_STATE_2026-12-02.md`,
`LIVE_CONTRACT_VERIFICATION_2026-12-02.md`.

---

## Workstream 1 — Cost protection: the cap exists, the governor is a stub

### What is actually enforced

`supabase/functions/ask-avenize/index.ts:87` counts today's `copilot_messages`
for the business and returns `429` at `CAP = 100`:

```ts
const CAP = 100
... .eq('role','user').gte('created_at', today) ... if ((count ?? 0) >= CAP) return 429
```

So **a per-business daily cap is in force**. It lives in the edge function, not
in the database.

### The finding that matters

`cost_governor()` and `cost_governor(uuid)` **exist live as stubs**:

```sql
RETURN jsonb_build_object('authorized',true,'status','ok','actions',jsonb_build_array());
```

That is the entire body. Both overloads check membership and then report
`status: 'ok'` unconditionally. The real governor — five tables
(`cost_governor_limits`, `customer_cost_ledger`, `provider_cost_catalog`,
`provider_module_map`, `usage_meter_monthly`) and four helper functions — was
never applied.

**This corrects the predecessor document**, which classified the cost governor as
`PARTIAL_OR_INCOMPATIBLE` on the grounds that "the capability exists as a single
function". The capability does not exist. A function that always answers "ok" is
a placeholder, and any surface that reads it as evidence of governance is being
misinformed.

### Financial exposure: lower than it appeared

`ask-avenize` contains **zero** references to `openai`, `anthropic` or any
provider endpoint. Answers are produced by the deterministic native reasoner and
recorded with `provider: 'native'`. There is no per-token cost to govern. The
exposure is compute and quota fairness, not spend.

### Remaining weaknesses

1. **The cap is not atomic.** Count-then-insert across two round trips: N
   concurrent requests can all read `count = 99` and all proceed. The overshoot
   is bounded by concurrency, not by policy.
2. **`copilot_daily_usage` counts but never enforces.** It is a reporting helper;
   anything that assumes it is a gate is wrong.
3. **The stub will keep answering `ok`.** Nothing distinguishes "governed and
   fine" from "not implemented". Either implement it or make it say so.

**Verdict:** no ongoing cost exposure from missing quota enforcement; one real
defect in the shape of a governance function that lies by omission.

---

## Workstream 2 — `staff_contracts.business_id`: fixed

### The defect, precisely

`src/pages/HumanResources.tsx:100` read:

```ts
supabase.from('staff_contracts').select('id', { count: 'exact' })
  .eq('business_id', businessId).eq('status', 'active')
```

Live `staff_contracts` columns: `id, staff_id, contract_type, start_date,
end_date, salary_amount, salary_frequency, status, created_at`. **There is no
`business_id`.** The query fails with `42703`, the error is swallowed by a
`catch` that only calls `console.error`, and `activeContracts` renders `0` for
every business.

### Why the fix is in the frontend, not a migration

Both RLS policies on `staff_contracts` scope through the staff row:

```
EXISTS (SELECT 1 FROM staff s WHERE s.id = staff_contracts.staff_id
        AND s.business_id = (SELECT get_current_staff.business_id ...))
```

So `staff.business_id` is already the single source of tenant truth for this
table. Adding a denormalised `business_id` would create a second source that can
disagree — the defect class this repository keeps re-finding. The correct fix is
to filter through the relation the table actually has.

### The fix

```ts
const staffIds = (staffRes.data ?? []).map((row: { id: string }) => row.id)
const contractRes = staffIds.length
  ? await supabase.from('staff_contracts').select('id', { count: 'exact' })
      .in('staff_id', staffIds).eq('status', 'active')
  : { count: 0 }
```

This preserves the multi-business semantics the original filter was trying to
express (the caller's *active* business, not every business RLS would permit),
without depending on a column that does not exist.

**Regression guard:** `tests/frontend/lib/staffContractsTenantQuery.test.ts` — two
tests. The first scans `src/` for any `staff_contracts` query filtering
`business_id` and fails if one reappears. The second asserts the staff-id scoping
is present. Both pass; `tsc -b` clean.

**Live safety:** the table holds **0 rows**, so there is no backfill risk and no
behavioural change for existing data.

---

## Workstream 3 — Comment intelligence: not restored, and why

`comment_attachments` (table), `notify_comment_mentions` and
`sanitize_comment_mentions` (functions) are absent live and defined in
`20261008200000_shadowed_schema_column_repair.sql`. Restoring them means applying
a migration, which is a production write and outside this pass's mandate.

What can be stated now:

- The frontend **reads** `comment_attachments`, so the page is broken on
  production today, not merely missing a feature.
- The migration exists and defines the contract, so this is deployment drift, not
  a repository defect.
- It must not be closed on "the migration applied". The page needs the table
  shape, both functions, and tenant isolation on the attachment rows verified
  against what the UI expects.

---

## Workstream 4 — The 13 drift columns, mapped to their owning migrations

| Column | Owning migration | Dependency note |
|---|---|---|
| `demand_activity.action` | `20260903150000_production_contract_reconciliation.sql` | 5 columns from one file — apply together |
| `demand_activity.details` | same | " |
| `demand_activity.entity_id` | same | " |
| `demand_activity.entity_type` | same | " |
| `demand_activity.lead_id` | same | " |
| `activity_timeline.entity_type` | `038_critical_infrastructure.sql` | pairs with `comments.entity_type` |
| `comments.entity_type` | `038_critical_infrastructure.sql` | " |
| `business_branding.custom_name` | `012_custom_branding.sql` | branding surface |
| `business_branding.custom_tagline` | `012_custom_branding.sql` | " |
| `cost_centers.name` | `031_business_infrastructure.sql` | finance surface |
| `meeting_captures.deleted_at` | `20260818500000_meeting_recording_capture_phase_b.sql` | soft-delete |
| `staff_benefits.staff_id` | `032_fix_plan_pricing.sql` | HR surface; verify against live `staff_benefits` shape before applying |

Three files account for 9 of the 13. This is not thirteen independent problems;
it is three migrations that did not land plus one paired column.

---

## Workstream 5 — Full contract probe: not done

The type/nullability/default/constraint/index comparison across the 246
frontend-read tables was **not** performed. It is the largest remaining evidence
gap and it is not a small job: it needs a per-table expected shape, which means
parsing `CREATE TABLE`/`ALTER TABLE` across 469 migrations or trusting the live
catalog as its own baseline (which would prove nothing).

Stating it plainly is better than reporting a partial probe as complete.

---

## What changed in this pass

| Item | Status |
|---|---|
| Cost cap enforcement | **Investigated — enforced in the edge function, 100/day** |
| `cost_governor` | **Investigated — live implementation is a stub that always returns ok** |
| `staff_contracts.business_id` | **Fixed in the frontend + regression guard** |
| Comment intelligence | **Not restored — needs a production apply, out of mandate** |
| 13 drift columns | **Mapped to three owning migrations** |
| Type/constraint probe | **Not done** |

## Next, in severity order

1. Apply `20261008200000` for comment attachments — a page is broken in production.
2. Apply `20260903150000` for `demand_activity` — five columns, one file.
3. Decide the `cost_governor` stub: implement it or make it report `not_implemented`.
4. Make the AI cap atomic (single statement or advisory lock) if the overshoot matters.
5. The type probe.

No convergence is declared. No production write occurred.

