# Batch 2 approval record — comments and attachments (2a / 2b)

**Status: PREPARED AND VERIFIED, NOT APPLIED.** Neither 2a nor 2b has run
against production.

| | |
| --- | --- |
| **2a** | `supabase/migrations/20261203121000_comments_canonical_schema.sql` |
| **2a rollback** | `docs/operations/rollback/20261203121000_comments_canonical_schema_rollback.sql` |
| **2b** | `supabase/migrations/20261008103000_comment_attachments_and_mention_notifications.sql` (corrected in place) |
| **Target** | Production `kgsgqvatyleetyquffya`, PostgreSQL 17.6 |

---

## 1. Findings that changed the plan

### F1 — `comments` is a 3-column stub (the real defect)

Production `public.comments`: `id, business_id, created_at`, **0 rows**.
`038_critical_infrastructure.sql:337` declares the canonical shape with
`CREATE TABLE IF NOT EXISTS`, so it was a no-op and its columns never landed.

The frontend (`src/pages/CommentsAndTimeline.tsx`) writes `user_id`, `content`,
`entity_type`, `entity_id`, `parent_id`, `depth`, `mentions`, and filters on
`entity_type`/`entity_id`. All of those fail today, so comment creation,
listing, editing and threading are all broken. Attachments are a later step in
a flow that never starts.

### F2 — The attachment migration cannot be defined on that shape

`CREATE TRIGGER … UPDATE OF mentions ON public.comments` requires the column.
Proven on scratch postgres:15: `ERROR: column "mentions" of relation "comments"
does not exist`. Because `apply_migrations_live.sh` runs psql without
`--single-transaction`, the bucket, four storage policies, the
`comment_attachments` table and its three policies would commit before that
failure — a half-applied feature.

### F3 — The mention function read a preference column that does not exist

It read `notification_preferences.mentions`; production has
`mention_notifications`. Adding a `mentions` column would create a second
representation of one preference, which can disagree with the first. The
function now reads `mention_notifications`, in both 2a and the corrected 2b
source file, so 2b cannot overwrite the fix.

### F4 — Existing `comments` policy is tenant-safe

`avenize_business_member_access` (ALL, `authenticated`) is
`staff.business_id = comments.business_id AND staff.user_id = auth.uid()`.
Enabling comments does not expose one tenant's comments to another. It does let
any member edit or delete any comment in their own business — a moderation
question, not a tenant-isolation defect, and out of scope here.

---

## 2. What 2a does

Additive only, no drops, no rewrites:

- adds 13 columns: `user_id`, `content`, `content_html`, `entity_type`,
  `entity_id`, `parent_id`, `depth`, `mentions`, `reactions`, `is_edited`,
  `is_deleted`, `edited_at`, `updated_at`
- adds `comments_parent_id_fkey` (guarded) and `comments_user_id_fkey`
  (guarded on `auth.users` existing)
- adds indexes on `(entity_type, entity_id)`, `(parent_id)`, `(created_at DESC)`
- applies the canonical `NOT NULL`s on `content`/`entity_type`/`entity_id`
  **only if no existing row would violate them**; otherwise it emits a notice
  and leaves them nullable for review
- replaces `notify_comment_mentions` with the `mention_notifications` version

No triggers, no bucket, no storage policies — those are 2b.

## 3. What 2b does (corrected)

Unchanged in scope from the original file, plus the preference fix:

- `files` bucket (private), four path-scoped `storage.objects` policies
- `comment_attachments` table, two indexes, RLS, three policies
- `sanitize_comment_mentions` + trigger (drops out-of-business and self mentions)
- `notify_comment_mentions` + trigger (preference-aware)

## 4. Verification — 2a

Production-shaped fixture: `comments(id, business_id, created_at)`, RLS on, the
real policy, `authenticated` granted. Applied with `--single-transaction`.

Columns: **3 → 16**, matching canonical 038.

| # | Case | Expected | Observed |
| --- | --- | --- | --- |
| T1 | creation — insert as the frontend does | accepted | `INSERT 0 1` |
| T2 | listing — filter by entity, roots only | 1 | 1 |
| T3 | editing — content + `is_edited` | updated | `UPDATE 1`, `t` |
| T4 | threading — reply via `parent_id`/`depth` | 1 reply | 1 |
| T5 | mentions — array persisted | `{U2}` | `{2222…}` |
| T6 | tenant isolation — business B member reads A | 0 rows | 0 |
| T7 | tenant isolation — business B writes into A | denied | RLS violation |
| T8 | `anon` | denied | `permission denied` |
| T9 | canonical NOT NULL — no `content` | rejected | not-null violation |

Idempotent: applied three times, exit 0 each time, still 16 columns.

## 5. Verification — 2b (after 2a)

Applied after 2a to the same fixture with `storage` and `file_attachments`
stubs.

Objects created: bucket `files` (1), `files_comment_*` storage policies (4),
`comment_attachments` policies (3), triggers on `comments` (2:
`trg_sanitize_comment_mentions`, `trg_notify_comment_mentions`).

| # | Case | Expected | Observed |
| --- | --- | --- | --- |
| B1 | mention of a user from another business | stripped | only the in-business id stored |
| B2 | in-business mention | 1 notification | 1 |
| B3 | mentioned user has `mention_notifications = false` | 0 | 0 |
| B4 | preference re-enabled | 1 | 1 |
| B5 | self-mention | dropped, 0 notifications | `{}`, 0 |

Idempotent: re-applied, exit 0, still 4 / 3 / 2 objects.

## 6. Rollback — data-preserving, not unconditional

`docs/operations/rollback/20261203121000_comments_canonical_schema_rollback.sql`
distinguishes the two states:

- **No comments written:** the guard passes, the columns and indexes are
  dropped. Verified: 16 → 3 columns, existing policy preserved.
- **Comments exist:** the guard **refuses** and reports the row count. Verified
  against 2 comment rows:

  ```
  ERROR: refusing to roll back 2a: 2 comment row(s) hold user data.
         Dropping the added columns would destroy it. Perform a forward repair instead.
  ```

Once the feature accepts real user data, a forward repair is the correct
action. Dropping the columns would delete comment text, threading and mentions.

2b rollback: `DROP TABLE comment_attachments`, drop the three
`comment_attachments` policies, drop the four `files_comment_*` storage
policies and the two triggers. The `files` bucket is left in place (empty) —
deleting it is a separate, explicit decision.

## 7. Ordering — non-negotiable

2b depends on `comments.mentions`. Applying 2b first reproduces F2. The two must
be applied in separate runs, with 2a verified before 2b starts.

## 8. Authorization

Not applied. 2a and 2b each need their own approval, and 2a must be verified in
production before 2b is considered.
