# G1 — PRODUCTION CHANGE APPROVAL REQUEST

**To:** the holder of production database change authority
**From:** engineering (executor — not an approver for this change)
**Date:** 2026-12-02
**Status:** awaiting approval. **Nothing has been applied.**

---

## 1. The ask

Authorize applying **one** migration to the production database:

| | |
|---|---|
| File | `supabase/migrations/20261008200000_shadowed_schema_column_repair.sql` |
| SHA-256 | `848a148c322f18dfb8b4d84264a11f33a08a7acb73499882b0f236e9c933b930` |
| Repo commit | `382db54` (last change to this file) |
| Evidence | `7b56f17`, addendum `338a5e5` |
| Scope | **this file only** |

Everything else is out of scope: not `20261008103000`, not G2, not G3, not the
13 `COMPATIBILITY_REQUIRED` tables, no deployment, no frontend change.

## 2. Why it matters

Three surfaces are non-functional in production today:

- **Comments** — `comments` holds only `id, business_id, created_at`; the page
  filters on `entity_type`, `entity_id`, `parent_id` and reads `*`. It cannot
  load or insert a comment.
- **Activity timeline** — same shape of failure.
- **Notification preferences** — the page writes six `sms_*` columns that do not
  exist; "Save preferences" fails with `42703`.
- **Comment attachments** — the `files` bucket does not exist, and the page
  uploads, deletes and signs URLs against it.

Measured, not inferred: `information_schema` and the live bucket list.

## 3. Risk

| | |
|---|---|
| Tables affected | `comments`, `activity_timeline`, `notification_preferences`, `file_attachments` — **all hold 0 rows** |
| Backfill | none needed |
| `NOT NULL` | applied only when no row would violate it; 0 rows means it applies cleanly |
| Destructive statements | none — no `DROP TABLE`, no `DROP COLUMN`, no rename |
| Idempotent | yes — `IF NOT EXISTS`, `DROP POLICY IF EXISTS` before every create |
| New surface | one private storage bucket (`files`) + 4 storage policies |
| Trigger risk | `notify_comment_mentions` fires on every comment insert; reviewed, see §5 |

## 4. Rollback

Drops only what the migration creates, and loses no data because the tables are
empty. Full DDL is in `PRODUCTION_REPAIR_PACKAGE_2026-12-02.md` §Rollback.
Deliberately **not** part of rollback: dropping the added columns (they are the
repair) and deleting the bucket (destructive, and unnecessary to revert code).

## 5. Evidence — and what it does not establish

`tests/database/55_comment_mention_isolation.sql`, six assertions, executed on a
disposable **PostgreSQL 15.20** instance:

- forged cross-business mention stripped; foreign user receives zero notifications
- same-business mention kept and notified
- preference suppression works
- RLS refuses a comment written into a foreign business
- trigger functions refuse direct invocation

Server-side: `NOTICE  55_comment_mention_isolation: ALL CHECKS PASSED`.
Negative control: with a pass-through sanitiser the suite fails at assertion 1;
restoring the real definition passes.

**This evidence does not establish:**
- the state of the production database (it is a reproduced environment);
- that the full 469-migration chain converges from clean;
- that a matching hash substitutes for your decision — it does not.

## 6. Execution protocol, if approved

1. Recompute SHA-256 immediately before applying; **stop on any mismatch**.
2. Confirm the target database and current migration state.
3. Apply **only** this file.
4. Run the schema and behavioural verification from the repair package.
5. Record actual outputs, including failures and deviations.
6. Stop. Do not proceed to G2, G3, or the 13 compatibility tables.

## 7. Separation of duties

Three distinct roles, none of which may be the same person:

| Responsibility | Owner | May not be |
|---|---|---|
| Approval | authorized change approver | the executor |
| Execution | designated executor | the approver |
| Post-application verification | **independent verifier** | **the executor** |
| Closure | approver, on the verifier's evidence | the executor |

The verifier receives `G1_VERIFICATION_PROTOCOL_2026-12-02.md` **before** the
migration — pre-registered expected outcomes, not a judgement made after seeing
the result.

**If no independent verifier is available, the outcome is `APPLIED — VERIFICATION
PENDING`, which is not closed.** A clean `psql` exit code is not a PASS.

## 8. Sign-off

| Field | Value |
|---|---|
| Approver | ______________________ |
| Executor | ______________________ |
| **Independent verifier** | ______________________ |
| Date | ______________________ |
| Hash confirmed equal to `848a148c…c933b930` | ☐ |
| Scope understood as this file only | ☐ |
| Decision | ☐ Approve  ☐ Reject  ☐ Defer |
| Verifier named and independent | ☐ |
