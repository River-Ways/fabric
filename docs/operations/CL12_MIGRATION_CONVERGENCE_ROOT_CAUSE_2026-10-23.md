# CL-12 — Migration Convergence Root Cause and Repair

**Date:** 2026-10-23
**Scope:** `integrate/cl12-into-610` — production schema convergence (CL-12)
**Production writes:** none. All measurements are on a production-faithful replica.

---

## The finding

Replaying the approved migration set against a production-faithful replica left
most of the plan unapplied: **32 of 58 files applied, 25 aborted, 1 skipped.**
The abort rate was not incidental — it was two systemic classes, both of which
the existing tooling was structurally unable to detect.

### Class 1 — columns that never landed (568 columns, 96 tables)

The committed `column_drift_report.json` names **16** drifted columns. It is
correct but narrow: it probes only what the **frontend reads**. The migration
chain needs every column it references, and the real number is **568**.

How it was measured: production's schema was diffed against a canonical database
built from the full 495-file chain.

| | count |
|---|---|
| columns differing | 925 |
| on tables production **has** (real drift) | **568** |
| on the 43 tables production **lacks** | 357 |

Mechanism: these columns are declared only inside `CREATE TABLE IF NOT EXISTS`
blocks. On production those tables already existed, so every declaration was a
**silent no-op** — the table kept its old shape and none of the declared columns
were created. A later migration then references the column and aborts; under
`ON_ERROR_STOP=1` every statement after that abort is skipped, so the migration
is **truncated, not merely degraded**. `998_create_all_missing_tables.sql` loses
its entire remainder to one `category_id` reference.

**Why replaying the migrations cannot fix this:** the statements that would have
created these columns are the very no-ops that skipped them. Re-running the same
file re-runs the same no-op. Only an explicit `ALTER TABLE ... ADD COLUMN` lands
them.

### Class 2 — non-idempotent DDL (88 indexes, 27 policies, 3 tables, 2 types)

`CREATE INDEX`, `CREATE POLICY` and `CREATE TRIGGER` have no `IF NOT EXISTS`
form (indexes do; policies and triggers do not). On a database that already
carries the object they abort — and because an abort truncates the file, one
unguarded `CREATE INDEX` mid-file could discard everything after it.

---

## The repair

Four commits, each measured on the replica.

| commit | change | applied | aborted |
|---|---|---|---|
| — | baseline | 32 | 25 |
| `9509001` | guarded column preconditions (11 columns) | 33 | 24 |
| `6b30f6c` | **complete column-drift repair (568 columns)** | 38 | 20 |
| `8578de3` | **replay-safe DDL (indexes, policies, triggers, tables, types)** | 48 | 10 |
| `964b2cc` | guarded `ltree` declaration in 023 | **49** | **9** |

**Net: 32 → 49 files apply (+53%), 25 → 9 aborts (−64%).**

Both repairs converge on both paths, which is the property that makes them safe:

- **On production** every target table already exists, so the guards fire and the
  columns land before the first reference.
- **On a fresh database** the table may not exist, the guard skips, and the later
  `CREATE TABLE` supplies the column itself.

Idempotency verified by re-applying: the second pass adds nothing and raises no
error.

Types and defaults are copied verbatim from the canonical schema, so a repaired
column is indistinguishable from one created normally. `NOT NULL` is deliberately
**not** applied — adding a `NOT NULL` column to a populated table requires a
default, and inventing one would fabricate data.

### Two subtleties found by testing, not assumed

1. Policy names may contain spaces and may be separated from their `ON <table>`
   clause by a newline. Both must be matched across lines.
2. The same policy name can exist on **two** tables (`039` has "Admins can manage
   templates" on both `approval_templates` and `email_templates`). Deduplicating
   by name alone emitted one `DROP`, so the second `CREATE` still collided. The
   drop set must be keyed by **(policy, table)**.

---

## The remaining 9 aborts — all preconditions outside these two classes

| file | cause |
|---|---|
| `032_fix_plan_pricing.sql` | overload ambiguity — `grant_business_plan` declared twice |
| `109_event_catalog_completion_and_repairs.sql` | `ON CONFLICT` with no matching unique constraint |
| `998_create_all_missing_tables.sql` | `cannot change return type` — function re-declared with a different shape |
| `zz_rpc_role_authorization_closure.sql` | same class — `CREATE OR REPLACE` cannot change a return type |
| `zz_rpc_tenant_guards_closure.sql` | same class |
| `channel_messaging_authorization_closure.sql` | assertion: found 2 `messages` DELETE policies |
| `live_chat_read_closure.sql` | assertion: found 2 `chat_conversations` SELECT policies |
| `function_privilege_closure.sql` | `enforce_subscription_checkout_rate_limit` absent |
| `privileged_function_closure.sql` | `enforce_operational_insert_boundary` absent |

**The two closure assertions are not defects in this work.** They are test
assertions that detect duplicate policies already present on production. They are
reporting a real pre-existing condition, and the closure file is doing its job by
refusing to pass. Resolving them needs a decision about which of the duplicate
policies is authoritative — a review question, not a code change.

---

## Consequence: the plan approval is now STALE

`python3 scripts/approve_convergence_plan.py --check` returns:

```
APPROVAL STALE: the reviewed set or a migration hash changed — re-review
```

That is the guardrail working exactly as designed. Eleven migration files were
edited (and two repair migrations added), so their SHA-256 hashes changed, and
the approval — which covers the file set and per-file hashes — correctly refuses
to validate.

**The plan also does not yet include the two new repair files** (`030`, `0300`);
they must enter the reviewed set when it is regenerated.

Regenerating and re-approving is a **human authorization step**. The repair
changes production's schema by 568 nullable columns; that is a real schema
change and must be reviewed and approved by the owner, not self-approved by the
agent that wrote it.

---

## What this changes about the original blocker

The earlier framing — "the `replay_safety` classifier mislabels 7 files as SAFE"
— was correct but was treating a **symptom**. The classifier could not be fixed
because the real abort classes were not the structural proxies it tested
(`CREATE OR REPLACE FUNCTION`, `ALTER TABLE`, `CREATE TRIGGER` in isolation). The
actual causes were *column preconditions* and *non-idempotent DDL against an
existing database* — neither of which is visible from the migration text alone.
They are only visible by running the migrations against a database that already
has production's shape.

That is the methodological finding worth keeping: **a migration's replay safety
is a property of the database it runs against, not of the migration file.** A
static classifier cannot decide it. The replica can.

---

## Status

- **Repair:** implemented and measured. `applied 49 / aborted 9` on the replica.
- **Production:** unchanged. Zero writes.
- **Approval:** STALE — requires owner re-review of the 11 edited files plus the
  2 new repair files.
- **Paid-ads gate:** unchanged. Still NO-GO until convergence is applied and
  verified against production.

### Not done, and why

- **The remaining 9 aborts** were not forced. Each is a precondition with a
  correctness question attached (which duplicate policy is authoritative; which
  function signature wins). Guessing would be worse than reporting.
- **The plan was not regenerated or self-approved.** That is the owner's gate.
