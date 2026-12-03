# Batch 2 approval record — 2026-12-03

**Status: PREPARED, NOT APPLIED.** No production change has been executed.

| | |
| --- | --- |
| **Target environment** | Production Supabase project `kgsgqvatyleetyquffya`, PostgreSQL 17.6 |
| **Affected objects** | `public.comments` (0 rows), `public.comment_attachments` (absent), storage bucket `files` (absent), `notification_preferences` |
| **Planned defect** | Comment attachments and mention notifications unavailable |
| **Actual defect** | **Comments themselves are non-functional.** Attachments are the smaller half of the problem |
| **Recommendation** | Split into 2a (repair `comments`) then 2b (attachments). Do not apply the migration as written |

---

## 1. Findings

### B2-F1 — `comments` is a 3-column stub in production (BLOCKING, and broader than the plan assumed)

Production `public.comments` has exactly three columns:

```
id, business_id, created_at        (0 rows)
```

`038_critical_infrastructure.sql:337` defines the canonical shape with
`CREATE TABLE IF NOT EXISTS`, so it was a no-op against the already-existing
table and its columns never landed. Same class as Batch 1's F1.

The frontend (`src/pages/CommentsAndTimeline.tsx`) writes:

```
insert({ business_id, user_id, content, entity_type, entity_id,
         parent_id, depth, mentions, ... })
select('*').eq('entity_type', …).eq('entity_id', …).is('parent_id', null)
update({ content, is_edited: true })
```

Every one of those references a column that does not exist. So comment
creation, listing, editing and threading all fail today — attachments are a
later step in a flow whose first step is already broken.

### B2-F2 — The migration aborts after committing half its work (BLOCKING)

`20261008103000` creates:

```
CREATE TRIGGER trg_sanitize_comment_mentions
  BEFORE INSERT OR UPDATE OF mentions ON public.comments …
```

`CREATE TRIGGER` validates the column list. Proven on scratch postgres:15
against production's actual `comments` shape:

```
ERROR:  column "mentions" of relation "comments" does not exist
```

Because the apply script runs `psql` without `--single-transaction`, the
statements before it commit first. Applying as written would leave:

- the `files` bucket created,
- four `storage.objects` policies created,
- `comment_attachments` table, two indexes, RLS and three policies created,
- `sanitize_comment_mentions()` created but never wired,
- the mention trigger and `notify_comment_mentions()` missing.

Not destructive (nothing is dropped), but a half-applied feature that looks
present and is not.

### B2-F3 — `notify_comment_mentions` reads a preference column that does not exist

The function reads `notification_preferences.mentions`. Production has
`mention_notifications` (the canonical column) and no `mentions`.

Adding a `mentions` column would create a second representation of the same
preference, which can disagree with the first. The correct fix is to read
`mention_notifications` in the function.

### B2-F4 — The storage policies are sound

Verified, no change needed: `files_comment_{read,insert,update,delete}` scope
by `split_part(name, '/', 1) = cs.business_id::text`, i.e. the first path
segment must be the caller's business. All four use `DROP POLICY IF EXISTS`
before `CREATE`, and the bucket insert uses `ON CONFLICT (id) DO NOTHING`, so
this half is idempotent.

## 2. Proposed scope

### 2a — repair `comments`, then mentions

1. Add the canonical columns additively (table is empty, so no backfill and no
   data risk): `user_id`, `content`, `content_html`, `entity_type`,
   `entity_id`, `parent_id`, `depth`, `mentions`, `reactions`, `is_edited`,
   `is_deleted`, `edited_at`, `updated_at`.
2. Leave them nullable initially. `038` declares `content`, `entity_type` and
   `entity_id` as `NOT NULL`; adding `NOT NULL` to an empty table is safe, but
   the app should be observed writing valid rows before the constraint is
   enforced.
3. Add the two indexes the app's query shape needs:
   `(entity_type, entity_id)` and `(parent_id)`.
4. Point `notify_comment_mentions` at `mention_notifications`.

Result: comment create/list/edit works. This is the change that actually
restores the user-visible capability.

### 2b — attachments

After 2a is verified: the bucket, the four storage policies, the
`comment_attachments` table and its three policies, the sanitize trigger, and
the mention trigger. Applied as-is once `comments.mentions` exists.

## 3. Verification plan

| # | Case | Expected |
| --- | --- | --- |
| 1 | member inserts a comment with content + entity refs | accepted |
| 2 | member lists comments for an entity | returns own business's rows |
| 3 | member inserts a comment into another business | denied |
| 4 | `anon` inserts a comment | denied |
| 5 | mention of a user outside the business | stripped by the sanitize trigger |
| 6 | attachment path with a foreign business prefix | storage policy denies |
| 7 | attachment linked to a comment in another business | policy denies |
| 8 | re-apply the migration | clean, no duplicate objects |

Cases 1–4 can be proven on scratch postgres:15 with the JWT stub before any
production change; 6–7 need the storage schema and are best proven on scratch
too.

## 4. Rollback

2a adds columns and indexes only — additive, no data movement:

```sql
DROP INDEX IF EXISTS idx_comments_entity;
DROP INDEX IF EXISTS idx_comments_parent;
ALTER TABLE public.comments
  DROP COLUMN IF EXISTS user_id,
  DROP COLUMN IF EXISTS content,
  DROP COLUMN IF EXISTS content_html,
  DROP COLUMN IF EXISTS entity_type,
  DROP COLUMN IF EXISTS entity_id,
  DROP COLUMN IF EXISTS parent_id,
  DROP COLUMN IF EXISTS depth,
  DROP COLUMN IF EXISTS mentions,
  DROP COLUMN IF EXISTS reactions,
  DROP COLUMN IF EXISTS is_edited,
  DROP COLUMN IF EXISTS is_deleted,
  DROP COLUMN IF EXISTS edited_at,
  DROP COLUMN IF EXISTS updated_at;
```

`comments` is empty, so dropping columns destroys no data. Rollback of 2b is
`DROP TABLE comment_attachments` plus `DROP POLICY` for the four
`files_comment_*` policies; leave the bucket (empty) or delete it explicitly.

## 5. Ordering constraint

2b depends on 2a (`comments.mentions`). Applying 2b first reproduces B2-F2.
The two must not be applied in one run.

## 6. Recommendation

Treat 2a as the Batch 2 deliverable. It is additive, it restores a capability
that is currently entirely absent, and its rollback destroys no data. Hold 2b
until 2a is verified, and fix `notify_comment_mentions` to read
`mention_notifications` rather than adding a duplicate preference column.
