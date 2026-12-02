# G1 EVIDENCE RECORD — 2026-12-02

The durable record for the G1 gate. Prose lives in
`G1_SECURITY_REVIEW_COMMENT_MENTIONS_2026-12-02.md`; this file holds the scope
statement, the environment, the commands and the verbatim outputs.

**Commit:** `382db54` · **Verdict:** PASS (bounded — see §6)

---

## 1. Scope of the authorization

**One production migration:** `supabase/migrations/20261008200000_shadowed_schema_column_repair.sql`

Commit `382db54` changed four files:

| File | Why |
|---|---|
| `20261008200000_shadowed_schema_column_repair.sql` | **the authorized migration** — F1–F3 applied here |
| `20261008103000_comment_attachments_and_mention_notifications.sql` | **not authorized, not applied.** Edited only because `tests/database/10_shadowed_schema_contract.sql` requires the two function definitions to stay byte-identical. Both files now define the same corrected functions, so either path converges; only one is being authorized |
| `tests/database/55_comment_mention_isolation.sql` | the G1 suite |
| `G1_SECURITY_REVIEW_COMMENT_MENTIONS_2026-12-02.md` | the review and addendum |

The authorization is for one file. Editing the second was a consistency
requirement, not a second production change.

## 2. F1–F3 present in the authorized migration

Verified by count against the file at `382db54`:

| Fix | Marker | Occurrences |
|---|---|---|
| F1 | `COALESCE(s.active, true)` | 1 |
| F2 | `SELECT DISTINCT s.user_id` | 1 |
| F3 | `REVOKE EXECUTE ON FUNCTION public.sanitize_comment_mentions` | 1 |
| F3 | `REVOKE EXECUTE ON FUNCTION public.notify_comment_mentions` | 1 |

Function bodies at both definition sites compare byte-identical.

## 3. Environment

```
postgres (PostgreSQL) 15.20
PostgreSQL 15.20 on x86_64-pc-linux-gnu, compiled by gcc (Debian 12.2.0-14+deb12u1) 12.2.0, 64-bit
```

| | |
|---|---|
| Build | theseus-rs static binaries, `postgresql-15.20.0-x86_64-unknown-linux-gnu` |
| Data directory | `/tmp/pgdata` (disposable, deleted after) |
| Listener | `-p 55432 -k /tmp -c listen_addresses=''` — Unix socket only, no TCP |
| Auth | `--auth=trust` on a loopback-free socket |
| Production | **not contacted.** Different host, no credentials in the session, zero writes |

Chain applied to the scratch database, in order:

1. `tests/database/ci_shim.sql` — `auth.users`, `auth.uid()`, `storage.*`, the `anon`/`authenticated`/`service_role` roles
2. `supabase/migrations/001_initial_schema.sql`
3. `supabase/migrations/013_notifications_calendar.sql`
4. **reproduced the live shadowed shape** — `comments`, `activity_timeline`, `file_attachments` created with `(id, business_id, created_at)` only, which is exactly what production holds
5. `supabase/migrations/20261008200000_shadowed_schema_column_repair.sql` — **applied clean against that shape**

## 4. Commands

```python
# apply the chain, then run the suite
cur.execute(pathlib.Path('tests/database/55_comment_mention_isolation.sql').read_text())
# PASS is reported when the script completes without raising; the suite raises
# 'TEST FAIL: …' on any violated assertion and rolls back.
```

```sql
-- negative control: replace the sanitiser with a pass-through
CREATE OR REPLACE FUNCTION public.sanitize_comment_mentions()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN RETURN NEW; END; $$;
-- then rerun the suite; then restore the definition from the migration and rerun
```

## 5. Verbatim outputs

```
RESULT: ALL CHECKS PASSED
```

```
negative control (pass-through sanitiser): FAIL: TEST FAIL: cross-tenant mention survived sanitisation
restored sanitiser:                        PASS
```

**Note on what these lines are.** They are the output of the Python runner, which
prints `RESULT: ALL CHECKS PASSED` when the script completes without raising. The
suite's own `RAISE NOTICE '55_comment_mention_isolation: ALL CHECKS PASSED'` was
**not captured** — psycopg2 does not print server notices by default. The pass is
established by the absence of an exception across six assertions that each raise
`TEST FAIL: …` on violation, and by the negative control proving those raises
actually fire. Recording the NOTICE line as if it had been observed would be
fabrication.

## 6. Assertions and their results

| # | Assertion | Result |
|---|---|---|
| 1 | forged cross-business mention stripped from `comments.mentions` | PASS |
| 2 | same-business mention kept and notified; foreign user 0 notifications | PASS |
| 3 | `notification_preferences.mentions = FALSE` suppresses delivery | PASS |
| 4 | insert into a foreign business refused by RLS | PASS |
| 5 | `notify_comment_mentions()` refuses direct invocation | PASS |
| 6 | sanitiser present and wired (setup guard) | PASS |

Assertions 1–3 and 5 run as role `authenticated` with `request.jwt.claims` set,
so RLS is in the path. Notification counts run as the owner, because another
user's notification rows are not client-readable by design.

## 7. Limitations of this evidence

1. **The full 469-migration chain was not replayed.** The scratch database
   reproduced the live shape and applied the migration under test. Full-chain
   convergence is a separate claim and is not established here.
2. **`send_notification`'s ACL was verified on live, not on the scratch
   instance.** Live: `SECURITY DEFINER`, `search_path = public, extensions, auth,
   storage, pg_temp`, ACL `postgres + service_role`, `anon` and `authenticated`
   cannot execute. On the scratch instance the function is owned by `postgres`
   and the suite runs as that owner, so the ACL was not exercised there.
3. **Assertion 2 was not separately reached under the negative control.** The
   control aborts at assertion 1, which establishes exactly the precondition
   assertion 2 depends on. The control therefore proves the suite detects a
   missing sanitiser; it does not prove assertion 2 fires independently.
4. **F4 (`entity_id` not validated) is unchanged** and was not tested. It is
   informational: a foreign entity id can appear in a notification payload, but
   RLS prevents reading the entity.

## 8. What G1 does not authorize

- G2 (shadowed branding/capture columns) — separate decision
- G3 (cost-governor semantics) — separate decision
- The 13 `COMPATIBILITY_REQUIRED` tables — unresolved, untouched
- Any deployment, frontend change, or merge
- PR #859 — untouched

After applying, the behavioural checklist in
`PRODUCTION_REPAIR_PACKAGE_2026-12-02.md` is the acceptance test. A successful
migration is not closure.

---

## 9. Addendum — harness made reproducible, and the server NOTICE captured

**Pinned artifact.** The authorized file is content-addressed, so authorization
refers to exact bytes rather than a filename:

```
848a148c322f18dfb8b4d84264a11f33a08a7acb73499882b0f236e9c933b930  supabase/migrations/20261008200000_shadowed_schema_column_repair.sql
```

Last changed by `382db54`. If the hash differs, the authorization does not cover it.

**Correction: the running instance did not survive.** The previous message said
the harness on port 55432 was "still up". That was true when written and false
when read — the container's `/tmp` was cleared between turns, taking the data
directory and the binaries with it. A running process is not a durable artifact.

**The harness is now a script:** `scripts/db-harness.sh`
(`start` / `chain` / `run` / `stop` / `destroy`). It downloads the static
PostgreSQL 15.20 build if absent, initialises a socket-only instance
(`listen_addresses=''`), applies the chain including the reproduced live shadowed
shape, and runs a test file. Rebuild from a warm cache is seconds.

**And the server NOTICE is now captured**, which §5 said was missing:

```
psql:tests/database/55_comment_mention_isolation.sql:122: NOTICE:  55_comment_mention_isolation: ALL CHECKS PASSED
PASS tests/database/55_comment_mention_isolation.sql
```

So both records now exist: the runner's no-exception result and the server's own
notice, from the same scripted run. The earlier caution was correct at the time
and is now superseded by a stronger record.

---

## 10. Decision record

| Control | Decision |
|---|---|
| Migration | `20261008200000_shadowed_schema_column_repair.sql` |
| Expected SHA-256 | `848a148c322f18dfb8b4d84264a11f33a08a7acb73499882b0f236e9c933b930` |
| Evidence | `7b56f17`, addendum `338a5e5` |
| Engineering recommendation | Authorize |
| Production authorization | **Pending an authorized human approver** |
| Execution | **Not authorized** |
| Scope | This migration file only |

Approval request routed to the production change authority in
`G1_APPROVAL_REQUEST_2026-12-02.md`. `scripts/apply_migrations_live.sh` has not
been run and must not be run on engineering's own initiative.

**Boundary restated:** the harness run supports the migration's test evidence in
its reproduced environment. It does not prove the production database's state,
and a matching hash is necessary for authorization but is not the authorization.
