# PG17 cross-user and XP reconciliation — 2026-10-23

Branch `fix/rpc-authorization-gate-and-writer-closure` (PR #601).
Engine: PostgreSQL 17.11, full migration chain applied from empty.

## Why this exists

A reviewer challenged a previously recorded finding: the XP cross-user write had
been logged as real **without reading the function bodies**. That was the correct
objection — the recorded name was wrong. Re-verification against
`pg_proc.prosrc` (not the migration text, and not the function name) found a
different and larger set. This document records what was actually measured.

## Method

Migrations are historical intent. What runs is the resolved body after every
`CREATE OR REPLACE` has settled, so the comparison is made against
`pg_proc.prosrc` on a database built from the whole chain — never against a
single migration file, and never against a function's name.

`scripts/audit_rpc_identity_guards.py` reports, per overload:

- `GUARDED` — the body ties the caller to `auth.uid()` (directly, or through
  `get_current_staff` / `is_platform_admin`).
- `REVOKED` — no in-body guard, but no client role holds `EXECUTE`. Unreachable
  is a valid closure; reporting it as a defect would be a false positive.
- `NO-GUARD` — reachable by a client role and unguarded. This is the failure.

Exit code is 0 only when no `NO-GUARD` remains.

## Findings, with the measurement that established each

### The original finding was wrong about the name, right about the class

`award_xp_with_streak` — the function previously recorded as the cross-user
writer — **does carry the identity guard**, and it is the latest definition
(`20260902100050`). The last-sorting closure file
(`zzz...z_anon_writer_closure.sql`) is **revoke-only**: it contains no
`create or replace function`, so it cannot strip a guard. Recorded and retracted.

The real cross-user writers are the ones the earlier pass did not rewrite:
`update_streak`, `update_user_streak`, and the **5-arg** overload of
`update_user_engagement`. The earlier hardening pass keyed by bare function name
and rewrote one overload per name, so the other overload was left behind.

### D-A — cross-user writes (MEASURED)

Caller A (`aaaa1111…`), victim B (`bbbb2222…`), as `authenticated` with A's JWT:

| call | before | after |
|---|---|---|
| `update_streak(B)` | `streak_days = 5`, `last_active_date = 2026-09-23` | `streak_days = 1`, `last_active_date = 2026-10-23` |
| `update_user_engagement(B, …)` | 0 engagement rows | row inserted against B |

Control: the same call against the guarded `award_xp_with_streak(B, 100)` raised
`ERROR: Not authorized`. That contrast is what distinguishes a real guard from a
missing one.

### D-B — replay-award (MEASURED, worse than reported)

`unlock_achievement` grants XP outside its `ON CONFLICT DO NOTHING` guard, so the
grant repeats on every call:

| calls for ONE achievement | XP on the target |
|---|---|
| 1 | 500 |
| 3 | **1500** |

The reward itself cannot be inflated — `achievements` is SELECT-only, so
`xp_reward` is catalog data, not client input. `award_xp` writes
`xp_transactions`, but the engagement/streak path writes nothing, so the abuse
left no trail.

### D-C — `award_xp_with_streak` was DEAD on every call

Its `RETURNS TABLE` output columns (`xp_total`, `streak_days`, …) shadow the
same-named table columns in `select … into … from user_xp`, so PostgreSQL raises
before any work:

```
ERROR: column reference "xp_total" is ambiguous
CONTEXT: PL/pgSQL function award_xp_with_streak(uuid,integer,text,text) line 7
```

The `20260923120000` output-column closure fixed eight functions of exactly this
class and missed this one. `GamificationContext.awardXP` calls it and swallows
the error with `console.error`, so the user still sees "Achievement Unlocked"
while no XP is ever recorded. **This is the same class as the `submit_timesheet`
bug** — worth checking the closure's coverage rather than trusting its list.

### D-D — `update_user_engagement` 5-arg was dead, and that masked D-A

The overload's `ON CONFLICT (user_id) WHERE session_id = …` matches **no unique
index** — the table has only `user_engagement_pkey(id)` plus two FKs and two
non-unique indexes. The INSERT therefore raised `42P10`, which accidentally
prevented the cross-user write. A bug is not a control; the guard is added
explicitly and the conflict target is made real.

### Residual writers

`advance_migration` is SECURITY DEFINER, browser-callable from
`MigrationPipeline.tsx`, and resolves its row by primary key with no ownership
test — `migration_jobs`' RLS policy is not in the path at all, because SECURITY
DEFINER bypasses it. Guarded with the canonical membership test.

`send_notification`, `update_account_balances`, `update_sso_session` and the
4-arg `bootstrap_business` have no browser caller, and every internal caller
(`broadcast_notification`, `notify_comment_mentions`,
`execute_automation_action`, `create_journal_entry`) is itself SECURITY DEFINER
and therefore reaches them as the owner. Those four are closed by revoke —
the stronger option.

## What was changed

| file | change |
|---|---|
| `…zzzz_cross_user_writer_and_xp_integrity_closure.sql` | identity guards on `update_streak`, `update_user_streak`, 5-arg `update_user_engagement`, `unlock_achievement`; replay guard via `GET DIAGNOSTICS ROW_COUNT`; output-column alias fix for `award_xp_with_streak`; unique index `user_engagement_user_session_key` |
| `…zzzzz_residual_writer_closure.sql` | membership guard on `advance_migration`; revoke `EXECUTE` on the four unreachable writers |
| `scripts/audit_rpc_identity_guards.py` | new probe (GUARDED / REVOKED / NO-GUARD) |

Both files are idempotent and guarded against absent objects.

## Verification

All of the following were executed, not inferred.

**Chain.** Fresh PostgreSQL 17.11, `ci_shim` then every migration:
**474/474 apply cleanly** (472 before this work + the two added here).

**Probe on the clean full-chain database.** 12 overloads audited —
5 GUARDED, 4 REVOKED, 3 GUARDED pre-existing; **0 `NO-GUARD`**. Exit 0.

**Behavioural, on the clean full-chain database:**

| # | check | result |
|---|---|---|
| T1 | A calls `update_streak(B)` | `Not authorized`; B unchanged (`5`, `2026-09-23`) |
| T2 | A calls 5-arg `update_user_engagement(B)` | `Not authorized`; 0 rows for B |
| T3 | A calls `unlock_achievement(B, …)` | `Not authorized`; B's XP still 500 |
| T4 | A calls 5-arg `update_user_engagement(A)` | 1 row — the legit path works (was `42P10`) |
| T5 | A calls `award_xp_with_streak(A, 250)` | returns 250 — the legit path works (was `42702`) |
| T6 | A unlocks one achievement 3× | 750 total = 250 + **one** 500 award |
| T7 | `anon` on the writers | `permission denied for function` |
| R1 | `authenticated` calls `send_notification` | `permission denied` |
| R2 | `authenticated` calls the other three | `permission denied` |
| R3 | `authenticated` calls `broadcast_notification` | reaches `send_notification` line 5 — the internal path survives the revoke |
| R4 | `anon` on all four | `permission denied` |
| R5 | A advances another business's migration job | `Not authorized` |

**Idempotency.** Each migration applied three times consecutively: exit 0, same
notices, assertions passed on every run.

## Two mistakes made and corrected during this work

Recorded because both were caught only by executing, not by reading.

1. **`pg_get_function_identity_arguments` includes parameter names.** Matching a
   bare type list against it never matched, so the four revokes were silently
   skipped while the block reported success. Fixed by comparing
   `format_type` over `proargtypes`, which is name-independent. A guard that
   cannot match its target looks identical to a guard that found nothing to do.
2. **`CREATE OR REPLACE FUNCTION` cannot remove a parameter default.** The 5-arg
   overload carries defaults on both `p_feature_name` and `p_duration_seconds`;
   re-declaring without them raised *"cannot remove parameter defaults from
   existing function"*. Both defaults are now preserved exactly.


## Session 2 — residual writers, and a P0 in time tracking

### Residual unguarded writers (all five closed)

The first pass left five. Each was read at source before choosing a remedy:

| function | remedy | why |
|---|---|---|
| `advance_migration(uuid,text)` | **guard** | SECURITY DEFINER and browser-called from `MigrationPipeline.tsx`; resolved its row by PK with no ownership test, and `migration_jobs`' RLS policy is not in the path because SECURITY DEFINER bypasses it. Now requires business membership. |
| `send_notification(uuid,text,text,text,jsonb,text)` | **revoke** | Inserts a notification for an arbitrary `p_user_id` — any authenticated user could push a phishing-shaped row into anyone's bell. No browser caller; every internal caller (`broadcast_notification`, `notify_comment_mentions`, `execute_automation_action`) is itself SECURITY DEFINER. |
| `update_account_balances(uuid)` | **revoke** | No browser caller, no internal caller. |
| `update_sso_session(...)` | **revoke** | No browser caller. |
| `bootstrap_business(text,text,text,text)` | **revoke** | Legacy overload taking `p_password_hash`; superseded by the 3-arg form (`p_user_id DEFAULT auth.uid()`), which is the one the app uses and which stays callable. |

Measured after apply: `authenticated` and `anon` get `permission denied` on all
four revoked functions; `advance_migration` on another business's job raises
`Not authorized`; and `broadcast_notification` — called as `authenticated` —
still reaches `send_notification` internally, so the revoke did not close a
working path. The probe now reports `GUARDED` / `REVOKED` / `NO-GUARD` and exits
non-zero only on `NO-GUARD`; **12 overloads audited, 0 `NO-GUARD`.**

### P0 — both time-tracking write paths were dead

Found while auditing the timesheet workstream. On PostgreSQL 17 against the full
chain, as `authenticated` with a real staff row:

```
select start_time_tracking('live timer', null, null);
ERROR:  null value in column "start_time" of relation "time_entries"
        violates not-null constraint

select add_manual_time_entry('manual', now() - interval '1 hour', now(), true, '{}');
ERROR:  null value in column "date" of relation "time_entries"
        violates not-null constraint
```

Not one row could be written. So the live timer could never start, manual time
could never be recorded, no timesheet could ever accumulate an entry to submit,
and `stop_time_tracking()` returned 0 because there was nothing to stop. The
existing timesheet suites all passed, because they insert into `time_entries`
directly rather than through the RPCs the UI actually calls.

Three NOT NULL columns were unpopulated:

| writer | missing |
|---|---|
| `start_time_tracking` | `start_time`, `date`, `hours` |
| `add_manual_time_entry` | `date`, `hours` |

`start_time` has been NOT NULL since `018_time_tracking.sql`. `date` and `hours`
were added and set NOT NULL by `20261008200500_shadowed_column_repair.sql`, which
applied NOT NULL only because it found zero NULL rows — true only because the
table was empty. Neither writer was updated.

Fixed by populating the columns, not by relaxing the constraints: `start_time` is
the entry's start by definition, `date` is that start's UTC calendar day, and
`hours` is the worked duration (`NULL` end time ⇒ 0, correct for a running
timer). Making them nullable would "fix" the insert while permitting time
entries with no start time, which is what the constraint exists to prevent.

Also added: at most one **running** timer per staff member, enforced by a partial
unique index, plus a row lock in `start_time_tracking` so a legitimate start is
serialised rather than failing on the index.

### Two mistakes made and corrected here

1. **The first index was over-broad.** Keyed on `status = 'active'` alone it
   rejected a legitimate row: `48_timesheet_lock_closure.sql` deliberately builds
   a *finished* entry (`end_time` set) that still carries `status='active'`, to
   test draft-timesheet recompute. That suite caught it. A running timer is
   precisely `status='active' AND end_time IS NULL`, so the index was narrowed to
   that predicate — it still closes the race, because both racing inserts write
   `end_time = NULL`. Suite 51 now asserts both directions: a finished `active`
   row is accepted, a second *running* row is refused.
2. **`ilike '%date%'` also matches "update".** The guard that decides whether a
   writer already populates `date` therefore matched any body containing
   `updated_at`, so the repair reported "left alone" and did nothing. Switched to
   word-boundary regex (`~ '\mdate\M'`). A guard that cannot distinguish its
   target from a substring is the same failure as the
   `pg_get_function_identity_arguments` bug above.

### Verification (executed)

- Fresh PostgreSQL 17, `ci_shim` then every migration: **475/475 apply cleanly**
  (472 before this work, +3 migrations).
- `time_entry_writer_repair.sql` applied three consecutive times: same notices,
  assertions passed, `left alone` on re-apply (idempotent).
- End-to-end as `authenticated`: timer starts → exactly 1 active; second start
  leaves exactly 1; stop returns real minutes and leaves 0 open; manual entry
  writes `hours = 1.50` for a 90-minute span; zero rows missing a NOT NULL
  column; `anon` denied.
- `tests/database/51_time_entry_writer_repair.sql` — PASS on the fixed chain.
  **NEGATIVE CONTROL: with the original bodies restored it fails with the exact
  production error** (`null value in column "start_time" ... violates not-null
  constraint`).
- `tests/database/49_anon_writer_closure.sql` — PASS after being made
  signature-precise (see below).
- `tests/database/50_cross_user_writer_and_xp_integrity.sql` — PASS.
- `tests/database/48_timesheet_lock_closure.sql` — PASS.

### A pre-existing suite was over-broad, and it was right to fail

`49_anon_writer_closure.sql` asserts every listed function stays executable by
`authenticated`, matching by **name only**. `bootstrap_business` has two
overloads: the live 3-arg form and a legacy 4-arg form taking `p_password_hash`
that no caller uses. Requiring the dead overload to stay executable would keep a
dead writer reachable — the opposite of the suite's purpose. The check is now
per-signature. Its declared-but-unused `v_app_fns` variable is now actually
consulted. Both negative controls still fire: revoking a live function fails it,
and granting `anon` fails it.

`award_xp_with_streak` also had its error *semantics* changed by the first pass —
the pre-existing definition raised a bare `raise exception`, and adding
`errcode = '42501'` made an authorization failure indistinguishable from a domain
error at the call site. Reverted to the original form; only the output-column
shadowing is repaired.


## Session 2 (continued) — a second P0 found by testing the first fix

While proving the `send_notification` revoke did not close a working path, the
control test surfaced a defect that had nothing to do with the revoke.

### P0 — mentioning a teammate made the whole comment fail

    insert into public.comments(business_id, content, entity_type, entity_id,
                                mentions, user_id) values (...);
    ERROR:  Notification recipient is not a member of this business

The **comment insert itself fails**, so a user cannot mention a colleague at all.

`comments` carries `trg_notify_comment_mentions` → `notify_comment_mentions` →
`send_notification`, and `send_notification` inserted only
`(user_id, type, title, body, data, priority)` — no `business_id`. Meanwhile
`enforce_notification_recipient_tenant` tests
`exists (select 1 from staff where user_id = new.user_id and business_id =
new.business_id)`. With `new.business_id` NULL that predicate is never true, so
the guard raises 42501 and the transaction unwinds. `broadcast_notification` was
broken the same way, and so was any other in-database caller.

**The guard is correct and was not weakened.** `business_id` is now resolved from
the **recipient's own staff membership**, which is the honest semantic: the
function accepts no business parameter, so it must not be able to place a
notification into one the recipient does not belong to. Two consequences are
deliberate:

- a caller-supplied `data->>'business_id'` is honoured **only** when the
  recipient is a member of it — a caller cannot aim a notification at a foreign
  business;
- a recipient with no staff row at all is **refused** rather than written with a
  NULL business, so the guard keeps its teeth instead of becoming vacuous.

### Proof this was not caused by the residual-writer revoke

Re-granting `EXECUTE` on `send_notification` to `authenticated` and repeating the
comment insert reproduced the identical error. The failure is inside the function
body, not at the permission check. The guard migration
(`zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql`) is
pre-existing on `main`.

### Verified

- `tests/database/52_notification_recipient_business.sql` — PASS. Five
  assertions: mentioning a teammate produces a notification; the row carries the
  recipient's real `business_id`; a recipient with no staff row is refused and
  nothing is written; a cross-business aim is refused and nothing crosses the
  boundary; `broadcast_notification` still reaches both members.
  **NEGATIVE CONTROL: restoring the original body fails with the exact
  production error.**
- End-to-end: mention notification created (`business_id` populated),
  cross-business aim refused, broadcast delivered to both members.
- Migration chain re-verified: **476/476 apply cleanly** on fresh PostgreSQL 17.

### The lesson that produced this

The defect was found by running a **control** — "did my revoke break a caller?"
— not by looking for notification bugs. The answer was no, and the control
surfaced a different P0 in the same function. A fix verified only for the case
it targets leaves the neighbouring case unexamined.

## Not claimed

No production deployment is claimed. The migrations are unapplied to the live
database and this branch is unpushed. The live database may differ from the
rehearsal chain, so everything here is verified against the chain, not against
production.
