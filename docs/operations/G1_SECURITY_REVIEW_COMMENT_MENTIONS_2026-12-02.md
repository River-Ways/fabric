# G1 SECURITY REVIEW — COMMENT MENTION NOTIFICATIONS

**Evidence baseline:** `29f1ac3`
**Subject:** `notify_comment_mentions` and its complete execution path
**Mode:** read-only static trace + live grant inspection. No production writes.
**Verdict: INCONCLUSIVE — G1 stays blocked.**

Not because the code looks wrong. Because the decision rule requires negative
cross-tenant tests *executed*, and I could not execute them: there is no Docker,
no Postgres server binary, and no root in this environment; the live database is
read-only and does not yet have the migration applied. A static pass is not a
test result, and I will not report one as the other.

---

## 1. The complete execution path

A client insert into `public.comments` traverses four layers:

```
INSERT INTO comments
  ├─ RLS WITH CHECK  comments_insert          (20261008200000:108-111)
  ├─ BEFORE INSERT   trg_sanitize_comment_mentions   → sanitize_comment_mentions()
  └─ AFTER  INSERT   trg_notify_comment_mentions     → notify_comment_mentions()
                                                        └─ public.send_notification()   (013)
```

### Layer 1 — RLS constrains the tenant before any trigger runs

```sql
CREATE POLICY comments_insert ON public.comments FOR INSERT TO authenticated
WITH CHECK (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND user_id = auth.uid()
);
```
`20261008200000_shadowed_schema_column_repair.sql:108-111`

**This is the load-bearing control.** Every downstream trigger reads
`NEW.business_id`, so if a caller could forge it, the whole chain would inherit
the forgery. It cannot: the `WITH CHECK` requires the row's business to be one
the caller holds a staff row in, and the author to be the caller.

### Layer 2 — the mention list is rebuilt from the database, not trusted

```sql
NEW.mentions := ARRAY(
  SELECT s.user_id FROM public.staff s
  WHERE s.business_id = NEW.business_id
    AND s.user_id = ANY(COALESCE(NEW.mentions, '{}'::uuid[]))
    AND s.user_id <> NEW.user_id
);
```
`20261008200000:334-344`, trigger at `:346-348`

The caller's array is treated as a *candidate set*, never as the result. Only
user ids that resolve to a staff row **in the comment's business** survive, and
self-mentions are dropped. A forged foreign user id cannot survive this filter
because that user has no staff row in `NEW.business_id`.

### Layer 3 — notification recipients come from the sanitised array

```sql
FOREACH v_user_id IN ARRAY NEW.mentions LOOP
  IF EXISTS (SELECT 1 FROM notification_preferences np
              WHERE np.user_id = v_user_id AND np.mentions = FALSE) THEN CONTINUE; END IF;
  PERFORM public.send_notification(v_user_id, 'mention', ...);
END LOOP;
```
`20261008200000:350-366`

Because `BEFORE` runs before `AFTER` on the same row, `NEW.mentions` here is
already the sanitised set. Recipients are therefore derived from a trusted
relationship (staff of this business), not from the request.

### Layer 4 — the privileged callee is not client-reachable

`send_notification` (`013_notifications_calendar.sql`) is `SECURITY DEFINER`
and inserts into `notifications` for any `p_user_id` it is given — it has no
business check of its own. That would be a cross-tenant write primitive if a
client could call it. **Measured live:**

```
send_notification: secdef=true  search_path=public, extensions, auth, storage, pg_temp
  acl: postgres=X/postgres | service_role=X/postgres
  anon can EXECUTE: False
  authenticated can EXECUTE: False
```

So the only caller is a definer function or the service role. Note the live
definition also carries a pinned `search_path` that `013`'s own text does not —
a later migration hardened it. The gap between the file and the database is
worth knowing, but the database is the authority here and it is correct.

---

## 2. Answers to the review questions

| Question | Answer | Evidence |
|---|---|---|
| Trusts caller-supplied business id? | **No** — RLS `WITH CHECK` constrains it | `:108-111` |
| Trusts caller-supplied comment id? | Not applicable on INSERT (`NEW.id` is generated/constrained) | `:256` |
| Trusts caller-supplied staff id? | **No** — `user_id = auth.uid()` in the policy | `:110` |
| Trusts caller-supplied recipients? | **No** — rebuilt from `staff` in the same business | `:337-343` |
| Every referenced object checked against the same business? | `staff` yes; `notification_preferences` is keyed by `user_id` only, which is safe because the id came from the filtered set | `:337`, `:356` |
| Recipients derived from trusted relationships? | **Yes** — `staff.business_id = NEW.business_id` | `:339` |
| Can it create cross-tenant notifications? | **Not by this path** — a foreign id has no staff row in `NEW.business_id` | `:339` |
| SECURITY DEFINER with fixed safe search_path? | **Yes** — both functions `SET search_path = public` (no `pg_temp`, so no temp-schema shadowing) | `:334`, `:350` |
| EXECUTE grants restricted? | **No** — neither function is revoked; Postgres grants EXECUTE to PUBLIC by default | see F3 |
| Trigger can invoke privileged operations with unintended side effects? | Only `send_notification`, with sanitised recipients | `:357` |

---

## 3. Findings

**F1 — LOW — deactivated staff can still be mentioned and notified.**
`sanitize_comment_mentions` filters on `business_id` only, not on `active`.
A user removed from the team keeps receiving mention notifications while their
staff row exists. Not a tenant leak; a hygiene defect.
*Correction:* add `AND COALESCE(s.active, true)` to the subquery. This is a
one-line change to the migration before G1.

**F2 — LOW — duplicate mentions produce duplicate notifications.**
`NEW.mentions` is not de-duplicated. `ARRAY[u, u]` sends two notifications for
one comment. *Correction:* wrap the array in `SELECT DISTINCT` in the sanitiser,
or `SELECT DISTINCT unnest(...)` in the notifier.

**F3 — LOW (defence in depth) — EXECUTE not revoked on either trigger function.**
Default `EXECUTE TO PUBLIC` remains. This is **not exploitable**: PostgreSQL
refuses to invoke a function returning `trigger` outside a trigger context
("trigger functions can only be called as triggers"), and test 5 asserts exactly
that. It is still inconsistent with the repository's pattern of revoking
client EXECUTE on definer functions. *Correction:* `REVOKE EXECUTE … FROM
PUBLIC, anon, authenticated;` after each definition.

**F4 — INFORMATIONAL — `entity_id` is caller-supplied and not validated.**
A comment may reference an entity id from another business. The notification
payload then carries that id to same-business recipients. RLS prevents them
reading the entity, so this is an opaque id in a JSON blob, not a disclosure.
*No correction required; record it.*

---

## 4. Tests — written, not executed

`tests/database/55_comment_mention_isolation.sql` (parses clean under `pglast`).
Five assertions with forged ids:

1. a mention of a user in another business is stripped from `comments.mentions`;
2. that user receives **zero** notifications;
3. a colleague in the same business is kept and **does** receive one;
4. `notification_preferences.mentions = FALSE` suppresses delivery;
5. an insert into a foreign business is refused by RLS;
6. both trigger functions refuse direct invocation.

**Execution status: BLOCKED.** No Docker, no `postgres`/`initdb` binary, no root
in this environment; the live database is read-only and lacks the migration.
This is the single reason the verdict is INCONCLUSIVE rather than PASS.

---

## 5. What flips the verdict to PASS

Run the suite against a fresh chain:

```bash
# on a machine with postgres:15
python3 scripts/check_migration_apply.py --database-url "$SCRATCH_DB_URL"
psql "$SCRATCH_DB_URL" -v ON_ERROR_STOP=1 -f tests/database/55_comment_mention_isolation.sql
# expect: NOTICE  55_comment_mention_isolation: ALL CHECKS PASSED
```

A negative control is required for the result to be trustworthy: with
`sanitize_comment_mentions` replaced by a pass-through (`NEW.mentions` unchanged),
assertion 1 and 2 must **fail**. If they still pass, the test is not measuring
what it claims.

---

## 6. Recommendation

| Gate | Recommendation |
|---|---|
| G1 — WS3 repair | **HOLD.** Not for a code defect; for a missing test execution. Apply F1–F3 first (three small edits), then run the suite. |
| G2 — shadowed columns | Unaffected by this review. Separate decision. |
| G3 — cost governor | Unaffected. Separate decision. |

If the team prefers to proceed without F1–F3, G1 can still be granted — none of
the three is a tenant-isolation defect, and the cross-tenant path is closed by
RLS plus the sanitiser. The cost is carrying three known low-severity defects
into production and fixing them in a follow-up migration.


---

# ADDENDUM — F1–F3 FIXED AND THE SUITE EXECUTED (2026-12-02)

**Verdict changes to PASS.** G1 may be recommended for production authorization.

## 1. The three fixes

Applied to **both** definition sites, which the existing
`tests/database/10_shadowed_schema_contract.sql` requires to stay byte-identical
(verified: the function bodies compare equal):

- `20261008103000_comment_attachments_and_mention_notifications.sql`
- `20261008200000_shadowed_schema_column_repair.sql`

| Finding | Change |
|---|---|
| F1 | `AND COALESCE(s.active, true)` added to the sanitiser subquery — a deactivated staff row is no longer a valid mention target; NULL (legacy) stays active |
| F2 | `SELECT DISTINCT s.user_id` — one notification per person however often they appear |
| F3 | `REVOKE EXECUTE ON FUNCTION … FROM PUBLIC, anon, authenticated` on both trigger functions |

Both files parse clean under `pglast`. The tenant boundary and the pinned
`SET search_path = public` are unchanged.

## 2. The environment

| | |
|---|---|
| Server | **PostgreSQL 15.20** (x86_64-pc-linux-gnu), theseus-rs static build |
| Instance | disposable, `/tmp/pgdata`, port 55432, socket only, `listen_addresses=''` |
| Production | **not contacted** — separate host, no credentials used, no writes |
| Chain applied | `ci_shim.sql`, `001_initial_schema`, `013_notifications_calendar`, then `20261008200000` |

The scratch database was given the **live shadowed shape** before the migration:
`comments`, `activity_timeline` and `file_attachments` created with
`(id, business_id, created_at)` only — exactly what production has. The migration
then applied clean against it, which is the state it exists to repair.

## 3. Results — 6/6 PASS

Run as role `authenticated` with `request.jwt.claims` set, so RLS is in the path;
notification counts run as the owner because another user's rows are not
client-readable by design.

| # | Assertion | Result |
|---|---|---|
| 1 | forged cross-business mention stripped from `comments.mentions` | **PASS** |
| 2 | same-business mention kept and notified; foreign user gets 0 notifications | **PASS** |
| 3 | `notification_preferences.mentions = FALSE` suppresses delivery | **PASS** |
| 4 | insert into a foreign business refused by RLS | **PASS** |
| 5 | `notify_comment_mentions()` refuses direct invocation | **PASS** |
| 6 | `sanitize_comment_mentions()` present and wired (setup guard) | **PASS** |

`NOTICE  55_comment_mention_isolation: ALL CHECKS PASSED`

## 4. Negative control — the suite can fail

With `sanitize_comment_mentions` replaced by a pass-through (`RETURN NEW;`):

```
negative control (pass-through sanitiser): FAIL: TEST FAIL: cross-tenant mention survived sanitisation
restored sanitiser:                        PASS
```

The control fails at assertion 1, which is the first assertion that can detect
it; assertion 2 is never reached because the suite aborts. That is the correct
ordering rather than a gap — assertion 1 establishes exactly the precondition
assertion 2 depends on. What the control proves is that the suite is measuring
the sanitiser and not passing by construction.

## 5. What this evidence does and does not cover

**Covered:** the trigger chain, both RLS layers (`comments_insert` and the
foreign-business refusal), the sanitiser, the notifier, the preference
suppression, the notification rows, and the grant posture — all against a real
PostgreSQL 15 server, with forged cross-business ids.

**Not covered:**
- The scratch database reproduced the live shape rather than replaying all 469
  migrations. The full-chain behaviour is unchanged by this work, but it was not
  re-run here.
- `send_notification`'s own ACL was verified on **live** (postgres + service_role
  only), not on the scratch instance, where it is owned by `postgres` and the
  test runs as that owner.
- The `notify_comment_mentions` body review stands as written; no cross-tenant
  path was found.

## 6. Gate recommendation

| Gate | Recommendation |
|---|---|
| **G1** | **PASS — recommend for explicit production authorization** of `20261008200000` only |
| G2 | Unchanged, separate |
| G3 | Unchanged, separate |

G1 authorizes one migration. It does not authorize G2, the 13 compatibility
tables, a deployment, or any frontend change. After applying, the behavioural
checklist in the repair package is the acceptance test — a successful migration
is not closure.
