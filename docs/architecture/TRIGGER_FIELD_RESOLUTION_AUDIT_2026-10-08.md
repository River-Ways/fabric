# Trigger field resolution — runtime-only defect class (2026-10-08)

Found during the Huly / Horilla source-level depth benchmark. Recorded here
because the class is invisible to every existing gate, and because the two
defects below were both live on `main`.

## The class

A plpgsql trigger function that reads `(NEW).col` or `(OLD).col` resolves the
field **at execution time**. Consequences:

- `CREATE OR REPLACE FUNCTION` succeeds even when `col` does not exist on the
  table the trigger fires on.
- The migration applies cleanly, so `check_migration_apply.py` stays green.
- No TypeScript, lint, or unit test can see it — the defect is in SQL, and the
  type checker never inspects plpgsql bodies.
- The first symptom is a **runtime write failure** on the affected table.

`COALESCE` is the sharp edge: it evaluates every argument, so a fallback naming
a column from a *different* table's stock model resolves that column even when
the value being read is already non-NULL.

## Defect 1 — `emit_inventory_low` blocked every product write (P0)

`059_event_emitter_triggers.sql`, re-declared in
`109_event_catalog_completion_and_repairs.sql`:

```sql
v_stock   := COALESCE((NEW).stock, (NEW).quantity, 0);
v_reorder := COALESCE((NEW).reorder_level, (NEW).reorder_point, 0);
```

`products` has none of `quantity`, `reorder_level`, `reorder_point`. Its real
columns are `stock` and `low_stock_threshold`. The function was trying to serve
two stock models (`products` and `inventory`) in a single `COALESCE` chain.

The trigger is attached to `products` for **INSERT and UPDATE**, so no product
row could be created or amended:

```
INSERT INTO products (...) -> ERROR: column "quantity" not found in data type products
```

Impact: product creation, inventory, purchase-order goods receipt, and the
`InventoryLow` event all depend on a product row existing. The failure was
silent to CI and total at runtime.

### Fix

`20261008120000_repair_inventory_low_field_resolution.sql`. Branch on
`TG_TABLE_NAME` so only the taken branch's fields are resolved — the pattern
`emit_payment_received` already uses correctly in the same migration set.

Two things the fix deliberately does **not** do:

- It does not add `quantity` / `reorder_level` / `reorder_point` to `products`.
  `products.stock` is the canonical on-hand quantity and
  `products.low_stock_threshold` the canonical threshold. A second column for
  the same fact is two representations that can disagree.
- It does not set `search_path = ''`. That is the usual hardening for a
  `SECURITY DEFINER` function, but the setting is **inherited by nested calls**,
  and `emit_business_event` references `business_events` unqualified. Pinning an
  empty search_path broke the nested insert with
  `relation "business_events" does not exist`. This was observed during
  verification — the first version of the fix introduced it.

A `CASE` expression cannot replace the `IF` here: its result branches are
compiled together, so naming an absent column raises regardless of which branch
is selected. This too was observed during verification.

## Defect 2 — 998's declarations were silently skipped

`998_create_all_missing_tables.sql` declares its schema with
`CREATE TABLE IF NOT EXISTS`. That is a **no-op** for every table an earlier
migration already created, so 998's column definitions never landed. Twenty of
its twenty-three tables were already defined.

Columns the application writes that never existed:

| Table | Columns | Consumer |
|---|---|---|
| `tasks` | `project_id`, `completed`, `completed_by`, `tags`, `subtasks`, `attachments` | task ↔ project link |
| `user_achievements` | `progress_current`, `progress_target`, `progress_percent`, `xp_reward`, `description`, `icon`, `earned_at` | `eventTracker.ts`, `GamificationContext.tsx` |
| `user_learning` | `business_id`, `learning_data`, … | `eventTracker.ts` |
| `user_xp` | `xp`, `last_activity_at`, … | gamification |
| `tickets` | `created_by`, `ticket_number`, `customer_phone` | support |
| `stock_movements` | `movement_type`, `quantity`, … | inventory |
| `analytics_events` | `properties` | `eventTracker.ts` |

`user_achievements` additionally had only a **non-unique** index on
`(user_id, achievement_key)`, so the upsert the app performs
(`onConflict: 'user_id,achievement_key'`) could not be inferred by Postgres and
would have failed even with the columns present.

### Fix

`zzzzzzzz_reconcile_998_shadowed_columns.sql` — additive `ADD COLUMN IF NOT
EXISTS` for each, plus the unique index the upsert requires. Duplicates on the
upsert key are collapsed first (keeping the highest-progress row), because the
index cannot be built on a database that already holds them.

## The guard

`tests/database/09_trigger_field_resolution.sql`, wired into `ci.yml` and
`avenize-chain-verification.yml`.

Detection has to be dynamic. A static scan over `pg_proc.prosrc` produced seven
false positives, because a reference can be valid in one `TG_TABLE_NAME` branch
and absent in another. The suite therefore performs the real writes:

1. product INSERT and UPDATE succeed;
2. `InventoryLow` fires exactly once on a threshold crossing, and not on a
   subsequent non-crossing write;
3. every app-referenced 998 column exists;
4. the task → project relationship persists;
5. the achievement upsert converges on one row;
6. writes to every trigger-bearing table succeed (products, invoices, payments,
   email_campaigns, staff);
7. a static companion flags only functions that neither branch on
   `TG_TABLE_NAME` nor catch `undefined_column`;
8. the **inventory** branch is exercised, not left as dead code.

Check 8 exists because the trigger is attached only to `products`, so the
`inventory` branch never runs in production — the same shape as the original
defect, where a reference sat broken in a path nothing exercised. The suite
attaches the trigger to `inventory`, performs a real insert and a threshold
crossing, and asserts one `InventoryLow` event scoped to that row. It also
confirmed `inventory` has no `reorder_point` column, so that fallback was
dropped from the repair rather than carried across.

Negative-tested: reintroducing the original `COALESCE` chain makes the suite
fail with the exact production error.

## Reusable lesson

`CREATE TABLE IF NOT EXISTS` in a later migration is not a schema assertion —
it is a silent skip. When a migration is the *intended* definition of a table an
earlier migration already created, its columns must be applied with
`ADD COLUMN IF NOT EXISTS`, or they will never exist. And any trigger reading
`(NEW)`/`(OLD)` must be proven by performing a write, because nothing upstream
of the database can see the failure.
