# Batch 2a — execution readiness (comments canonical schema)

**Status: PREPARED AND VERIFIED. NOT APPLIED. SEPARATE AUTHORIZATION REQUIRED.**

Batch 1a's authorization does not cover this migration.

| | |
| --- | --- |
| Migration | `supabase/migrations/20261203121000_comments_canonical_schema.sql` |
| Rollback | `docs/operations/rollback/20261203121000_comments_canonical_schema_rollback.sql` |
| Scope | `comments` schema only. Attachments, bucket, storage policies and mention triggers are Batch 2b |
| Data at risk | none — the table is empty |

---

## 1. Live production state (re-read 2026-12-03)

```
public.comments columns: id uuid, business_id uuid, created_at timestamptz   (3)
ROW COUNT: 0
policy: avenize_business_member_access [ALL] to authenticated
        USING/WITH CHECK: EXISTS (SELECT 1 FROM staff s
                          WHERE s.business_id = comments.business_id
                            AND s.user_id = auth.uid())
```

Related objects: `comment_attachments` **absent**, `mention_notifications`
**absent** (the preference lives in `notification_preferences.mention_notifications`,
which exists), `notifications` present with 0 rows.

The migration adds 13 columns to reach the 16-column canonical shape, plus two
FKs, three indexes and the `notify_comment_mentions()` function.

---

## 2. Dependency validation

The mention function calls `send_notification(...)` and reads
`notification_preferences.mention_notifications`. Both were checked against
production before trusting the migration:

| Dependency | Result |
| --- | --- |
| `notification_preferences.mention_notifications` | present |
| `send_notification(uuid,text,text,text,jsonb,text)` | present, `postgres`-owned, SECURITY DEFINER |
| `send_notification` **actually works** | **NO — see §4** |

---

## 3. Behaviour matrix (production-shaped fixture, 3-column `comments`)

Applied with `--single-transaction`. Result: 16 columns, `content`/`entity_type`/
`entity_id` set NOT NULL.

As an authenticated `staff` member of business A:

| # | Case | Result |
| --- | --- | --- |
| T1 | create comment in own business | ALLOWED |
| T2 | create comment in a foreign business | DENIED (RLS) |
| T3 | edit own comment | ALLOWED |
| T4 | reply (threading via `parent_id`, `depth`) | ALLOWED |
| T5 | own business sees | 2 rows |
| T6 | foreign business sees | 0 rows |
| T7 | **edit another member's comment** | **ALLOWED** |

Tenant isolation holds. Creation, editing and threading work.

### 3.1 Observation requiring a product decision (T7)

The surviving policy is `FOR ALL` scoped to business membership. Any member can
update or delete **any** comment in their business, including other people's.
For a comments system the usual intent is: author edits their own, admins
moderate, everyone reads. That is a policy split (SELECT/INSERT business-wide;
UPDATE/DELETE author-or-admin), **not** part of 2a, and it should not be bundled
into a schema migration. It is recorded here so it is not silently inherited.

---

## 4. Blocker: mentions cannot notify (affects Batch 2b, not 2a alone)

`send_notification` writes `body` and `data`; the live `notifications` table has
`message` and neither of those. Confirmed on production:

```
send_notification(...) -> ERROR: column "body" of relation "notifications" does not exist
```

Eight of the nine functions that insert into `notifications` use `message`; only
`send_notification` uses `body`. Three writers also expect a `data` column, which
is absent. Both `create_notification` overloads are denied to `authenticated`.

Seven functions call `send_notification`, including `execute_automation_action`,
`generate_meeting_report`, `broadcast_notification` and the workflow executors.
**Notifications are broken across automations, meeting reports and broadcasts**,
which is consistent with `notifications` holding 0 rows.

Effect on this batch, demonstrated with 2b's trigger attached on top of 2a:

| Case | Result |
| --- | --- |
| comment mentioning a user with mentions ON | **DENIED** — `column "body" … does not exist` |
| comment mentioning a user with mentions OFF | ALLOWED (loop skips the send) |
| comment with no mentions | ALLOWED |

So 2b's `AFTER INSERT` trigger would make comment creation **fail** for any
comment that mentions a user whose notifications are enabled (the default).

**Consequence:** 2a is safe to apply on its own. 2b is blocked until
`send_notification` is repaired.

### 4.1 Verification-integrity note

An earlier fixture on this machine stubbed `send_notification` as
`begin return; end`. Against that stub the mention tests passed and the defect
above was invisible. This record uses the real function body dumped from
production. A stubbed dependency is not a test.

### 4.2 Recommended fix (separate change, needs authorization)

- `send_notification`: insert `message = p_body` instead of `body`.
- Add `data jsonb DEFAULT '{}'` to `notifications` — three existing writers
  already require it, so this is the canonical column rather than a new concept.
- Leave `action_url` alone; `link` and `action_text` already exist.
- Optionally wrap the mention notification in a best-effort handler so a
  notification failure can never block a comment — with a visible warning, not a
  silent swallow.

---

## 5. Rollback

`20261203121000_comments_canonical_schema_rollback.sql` refuses to run if
`comments` contains rows (it drops columns, which would lose data), and succeeds
against the current empty table. Verified in both directions.

---

## 6. What is being requested

Authorization to apply **only**
`20261203121000_comments_canonical_schema.sql` with `--single-transaction`,
followed by post-apply verification of create / list / edit / threading /
tenant isolation against production.

Not requested: 2b, the notification repair, the policy split, or the analytics
changes.
