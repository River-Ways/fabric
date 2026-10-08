# Huly / Horilla depth benchmark — final ledger (2026-10-08)

Source-level benchmark of the two repositories the directive names for depth:
Huly (Business OS relationship model) and Horilla (HR depth). Read against the
Avenize tree, not against README claims. Governed by
`docs/OPEN_SOURCE_CAPABILITY_CONSTITUTION.md` — learn before implementing,
Avenize remains the system of record, no dependency is added for a feature we
already own.

Scope note: this was deliberately narrow. The directive says depth, not feature
count, and forbids another shallow sweep. Two repositories, inspected where they
differ materially from Avenize, with the findings below. Everything verified by
reading the Avenize source and, where a defect was claimed, by executing it.

## Ledger

| Benchmark | Finding | Avenize gap | Priority | Implementation | Tests | Status |
|---|---|---|---|---|---|---|
| Huly | Relationship model is generic: a `Document` can relate to any object via a typed reference, so people/work/projects compose without per-pair tables | Avenize has `entity_relationships` + `link_entities` (060) and `recursive_neighbors` — the same generic-edge idea, already present | none | none | — | **Already equivalent** |
| Huly | Activity is a first-class stream per object, not a per-module log | Avenize has the event bus (`business_events`, 058/059/090) + `useBusinessPulse` realtime consumer + audit trail (056) | none | none | — | **Already equivalent** |
| Huly | Task↔Project is a stored relation, not an inferred one | **`tasks.project_id` did not exist on any live database** — 998 declared it with `CREATE TABLE IF NOT EXISTS`, a no-op because 001 already created `tasks` | **P0** | `zzzzzzzz_reconcile_998_shadowed_columns.sql` adds it additively | `tests/database/09_trigger_field_resolution.sql` §4 | **Closed** |
| Huly | Every list surface has a stable empty/loading/error contract | Avenize has the gamified `EmptyState` + skeleton primitives; covered by the UX suites | none | none | — | **Already equivalent** |
| Huly | Object writes cannot fail silently — the write path is proven by the server | **Every `products` INSERT/UPDATE raised `column "quantity" not found in data type products`** (`emit_inventory_low` named columns absent from `products`) | **P0** | `20261008120000_repair_inventory_low_field_resolution.sql` — branch on `TG_TABLE_NAME` | `tests/database/09_...sql` §1, §2, §6 | **Closed** |
| Horilla | Employee is a first-class identity with avatar, department, reporting line, lifecycle state | Avenize `staff` has profile fields (083), `Avatar` component, `department_id`, manager, `active`; onboarding/offboarding and self-service exist | none | none | — | **Already equivalent** |
| Horilla | Attendance is a session with an open/close invariant, never two open sessions for one employee | Avenize enforces this — `fix/attendance-invariant-and-calm-home` (PR #406) is open on this same closeout | none | tracked separately | — | **In flight** |
| Horilla | Leave balances are ledger-derived, not a mutable counter | Avenize has `leave_requests` + `update_leave_balance` with an approval guard (Session 25) | none | none | — | **Already equivalent** |
| Horilla | HR documents attach to the employee record | Avenize has `staff_documents` + the private `documents` bucket with signed-URL access | none | none | — | **Already equivalent** |
| Keycloak (via Huly's session model) | A session action must never exceed its intended scope | **`supabase.auth.signOut()` defaults to `scope: 'global'`; Login.tsx called it bare, so cancelling the MFA challenge signed the user out of every device** | **P0** | `Login.tsx` → `{ scope: 'local' }`; checker extended + wired into CI | `scripts/check_session_lifecycle.py` §6 (negative-tested) | **Closed** |

## Why two P0s surfaced from a "depth" benchmark

Both are the same class, and it is the class this directive is right to target:
**the codebase asserted a capability that the running system did not have.**

- `998_create_all_missing_tables.sql` declares its schema with
  `CREATE TABLE IF NOT EXISTS`. For the 20 of its 23 tables an earlier migration
  already created, that statement is a **silent skip** — the columns it lists
  never landed. Nothing in the tree records "998's definition was ignored".
- `emit_inventory_low` read `(NEW).quantity` / `reorder_level` / `reorder_point`
  from `products`, which has none of them. plpgsql resolves a record field at
  execution time, so the function compiled, the migration applied cleanly, and
  the type checker never sees a plpgsql body. Every product write failed.

Both were invisible to `check_migration_apply.py`, to `tsc`, to lint, and to
1088 unit tests, because none of them performs a write against a real database
and observes the result. Huly and Horilla both treat the object write path as
something the server proves; that is the principle that found these.

## What was deliberately NOT done

Per Rule 1 and the anti-scope-creep rule:

- No Huly/Horilla code, dependency, or visual pattern was imported. Both are
  reference implementations for this exercise.
- `quantity` / `reorder_level` / `reorder_point` were **not** added to
  `products`. `products.stock` is the canonical on-hand quantity and
  `low_stock_threshold` the canonical threshold; a second column for the same
  fact is two representations that can disagree. The trigger was corrected to
  read the canonical columns instead.
- No new dashboard, settings surface, or module was added. Neither benchmark
  justified one — the relational, activity, HR and identity capabilities the
  directive asks about already exist in Avenize.
- The `inventory` branch of `emit_inventory_low` was kept (it serves the second
  stock model) but its absent `reorder_point` fallback was dropped, and the
  branch is now exercised by the test rather than left as dead code.

## Note on the reported session message

"That session is too old to close automatically. Ask an admin to correct it."
does not exist in this repository — no source, migration, or document contains
it, and it is not a GoTrue string for a scope this application uses. Nothing was
suppressed. The reachable session-lifecycle defect was the unscoped `signOut()`
above, and it was corrected at the lifecycle level rather than by hiding a
message.

## Evidence

- `docs/architecture/TRIGGER_FIELD_RESOLUTION_AUDIT_2026-10-08.md`
- `supabase/migrations/20261008120000_repair_inventory_low_field_resolution.sql`
- `supabase/migrations/zzzzzzzz_reconcile_998_shadowed_columns.sql`
- `tests/database/09_trigger_field_resolution.sql` (12 assertions, negative-tested)
- `scripts/check_session_lifecycle.py` (extended; wired into two workflows)
