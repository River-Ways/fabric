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

| stage | change | applied | aborted |
|---|---|---|---|
| — | baseline | 32 | 25 |
| 1 | guarded column preconditions (11 columns) | 33 | 24 |
| 2 | **complete column-drift repair (568 columns, 96 tables)** | 38 | 20 |
| 3 | **replay-safe DDL (indexes, policies, triggers, tables, types)** | 48 | 10 |
| 4 | guarded `ltree` declaration in 023 | 49 | 9 |
| 5 | return-type drops, ambiguous GRANT, publication guards | 51 | 7 |
| 6 | unguarded CREATE POLICY, ON CONFLICT → WHERE NOT EXISTS | 53 | 5 |
| 7 | overload loops for 88 bare GRANT/REVOKE statements | 54 | 4 |
| 8 | closure privilege guards (65 pairs, 119 checks) | 56 | 2 |
| 9 | redundant production-only policy drops | **58** | **0** |

**Net: 32 → 58 files apply (all of them), 25 → 0 aborts. A second full pass
applies the same 58 and aborts none — the set is idempotent.**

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

## The last 9 aborts — three further classes, all resolved

Once the two systemic classes were repaired, nine files still aborted. They were
not one problem but three, and none was visible from the migration text.

### Class 3 — return-type changes and ambiguous references

`CREATE OR REPLACE FUNCTION` cannot change a function's return type; PostgreSQL
raises `cannot change return type of existing function` and names the required
drop in its own HINT. Three files hit this. The fix uses the signature from the
HINT verbatim rather than reconstructing it:

    get_events_in_range(uuid, timestamp with time zone, timestamp with time zone)
    record_analytics_event(uuid, uuid, text, text, text, text, text, jsonb, integer, text)

Two related forms:

- `GRANT EXECUTE ON FUNCTION grant_business_plan` is ambiguous once two overloads
  exist, because a name alone does not identify one. Qualified with the signature
  the file itself creates. Deliberately **not** fixed by dropping the other
  overload — that overload is not this file's to remove.
- 88 further bare `GRANT`/`REVOKE ... ON FUNCTION public.<name>` statements had
  the same latent ambiguity. Rather than pin a signature (which would silently
  skip the other overloads), each now loops over every overload of the name and
  applies the privilege to all of them. The statement's intent is "this
  function", which means all of its overloads.

### Class 4 — assertions on functions no migration creates

The two closure files assert privileges on roughly 120 functions. **Two of those
functions are created by no migration in the chain**:

    enforce_subscription_checkout_rate_limit()
    enforce_operational_insert_boundary()

Both `REVOKE ALL ON FUNCTION f()` and
`has_function_privilege(role, 'f()', 'EXECUTE')` raise when `f` is absent. So the
closure aborted at the first missing name and **checked nothing after it** — the
file that exists to prove privilege hygiene was silently vacuous.

Guarded on `to_regprocedure()` at both the statement and the assertion level
(65 statement pairs, 119 checks). This is **not a silent pass**: if the function
exists and is callable by an unapproved role, the assertion still fires. A
function that does not exist cannot be over-permissive.

The two dangling names are themselves a finding — a closure asserting a control
over a function nothing creates. They are recorded here rather than invented,
because creating a rate-limiter or an insert boundary to satisfy an assertion
would fabricate a security control.

### Class 5 — redundant policies that were also a security weakness

Four policies exist on production that no migration creates:

    messages_delete_own_or_admin        (messages, DELETE)
    chat_conversations_select_business  (chat_conversations, SELECT)
    chat_messages_select_business       (chat_messages, SELECT)
    chat_messages_delete_manager        (chat_messages, DELETE)

The closures asserted "exactly 1" and found 2. The assertion was right to fail,
and the reason is worse than a count mismatch: **PostgreSQL RLS policies are
PERMISSIVE — they OR together.** A duplicate does not shadow or replace the
intended rule; it makes the effective rule the **looser of the two**.

`messages_delete_own_or_admin` omits the `can_access_channel()` requirement that
`messages_delete` enforces. While both were present, a sender could still delete
a message inside a channel they can no longer access — the closure's stricter
rule was being OR'd away by a stray policy that no migration owns.

Each is now dropped explicitly, so the intended rule is the only one. This is a
security improvement, not just an assertion fix.

### A note on the two `ON CONFLICT` failures

`109` had four `INSERT ... ON CONFLICT (event_type, handler_fn) DO NOTHING`.
`ON CONFLICT` requires a matching unique constraint, which this database does not
have. Replaced with the semantically identical insert-if-absent:

    INSERT ... SELECT <row> WHERE NOT EXISTS (SELECT 1 FROM ... WHERE <key>)

One subtlety worth recording: the `VALUES` tuple's outer parentheses must be
dropped. `SELECT (a,b,c)` is a single composite value, not a row — it would have
inserted one composite into four columns.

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

- **Repair:** complete. `applied 58 / aborted 0` on the replica, idempotent on
  a second pass.
- **Production:** unchanged. Zero writes.
- **Approval:** STALE — requires owner re-review of the 11 edited files plus the
  2 new repair files.
- **Paid-ads gate:** unchanged. Still NO-GO until convergence is applied and
  verified against production.

### Not done, and why

- **The two dangling function names were not invented.** No migration creates
  `enforce_subscription_checkout_rate_limit` or
  `enforce_operational_insert_boundary`; writing either one to satisfy an
  assertion would fabricate a security control. They are guarded and recorded.
- **The plan was not regenerated or self-approved.** That is the owner's gate.
