# WS3 — COMMENT INTELLIGENCE: PRODUCTION REPAIR READINESS

**Baseline:** `4da6a7b` · **Mode:** read-only · **Status:** ready for review, NOT applied

---

## 1. The exact frontend contracts (read from source, not assumed)

### `CommentsAndTimeline.tsx` — comments

```ts
.from('comments')
.select('*')
.eq('entity_type', entityType)
.eq('entity_id', entityId)
.is('parent_id', null)
.order('created_at', { ascending: true })
```

The query filters on **three columns that do not exist live** (`entity_type`,
`entity_id`, `parent_id`) and reads `*`, so every non-key column of the canonical
shape is consumed: `content`, `content_html`, `user_id`, `depth`, `mentions`,
`reactions`, `is_edited`, `is_deleted`, `edited_at`, `updated_at`.
Live `comments` is `id, business_id, created_at` — **the page cannot load or
insert a single comment.** Confirmed, not inferred.

### `CommentsAndTimeline.tsx` — timeline

```ts
.from('activity_timeline').select('*')
.eq('entity_type', entityType).eq('entity_id', entityId)
```

Same shape of failure. Live is `id, business_id, created_at`.

### `Notifications.tsx` — preferences

```ts
.from('notification_preferences').select('*').eq('user_id', staff.user_id).maybeSingle()
setPreferences({ ...defaultPreferences, ...data })
```

`select('*')` plus a spread means every column the page writes must exist or the
save fails with `42703`. The migration adds the 24 `in_app_*` / `email_*` /
`sms_*` columns.

### Storage — the `files` bucket is required, not optional

Three call sites in the same page:

| Line | Call |
|---|---|
| 366 | `storage.from('files').upload(storagePath, file, …)` |
| 384 | `storage.from('files').remove([storagePath])` |
| 420 | `storage.from('files').createSignedUrl(storagePath, 3600)` |

**The `files` bucket does not exist live** (live buckets: announcements, Avatar,
avatars, brand-assets, capture-attachments, data-exports, documents,
expense-receipts, meeting-captures, meeting-recordings, receipts, signatures).
So comment attachments cannot upload, delete or sign a URL today. The migration
creates the bucket and four business-scoped policies on `storage.objects`.

This resolves the open question from the previous pass: **uploads use `files`,
not `documents`.** Do not redirect them to `documents` — the policies are written
for a business-prefixed path in `files`.

---

## 2. What the migration changes, in order

| # | Object | Change | Risk |
|---|---|---|---|
| 1 | `comments` | +13 columns, +`parent_id`, +4 indexes, 4 RLS policies re-keyed on `get_current_staff()` | Low — additive; `NOT NULL` only applied when no row violates it |
| 2 | `activity_timeline` | same class of repair | Low |
| 3 | `notification_preferences` | +24 columns, 3 own-row policies | Low, **but verify the page's payload names** |
| 4 | `comment_attachments` | new table, 2 indexes, 3 policies, grant | Low — FKs all resolve live |
| 5 | `files` bucket | new bucket, private | Low — new surface |
| 6 | `storage.objects` | 4 policies scoped to `bucket_id = 'files'` | Medium — confirm path convention matches `upload()` |
| 7 | `sanitize_comment_mentions`, `notify_comment_mentions` | 2 functions + 2 triggers on `comments` | Medium — triggers fire on every comment write |

## 3. Tenant isolation

Every new policy is business-scoped:

- `comments`, `activity_timeline`, `notification_preferences`: re-keyed on
  `get_current_staff()` (the canonical helper), not the old `business_id IN
  (SELECT id FROM businesses)` pattern that was a cross-tenant leak in this repo.
- `comment_attachments`: read scoped to `get_current_staff()`; insert additionally
  requires the comment and the file to belong to the **same** business as the
  row being inserted; delete requires the caller to be the creator.
- `storage.objects`: four policies, each requiring a business the caller belongs
  to, keyed on the `files` bucket.

The insert policy is the strongest of the set: it prevents attaching a file from
business A to a comment in business B, which the naive membership check alone
would allow.

## 4. Pre-application checklist

- [ ] Confirm the 24 preference column names match `defaultPreferences` keys in
      `Notifications.tsx`. A mismatch swaps one `42703` for another.
- [ ] Confirm the storage path convention in `upload()` matches the policy's
      business-prefix test.
- [ ] Confirm no other surface already writes `comments` with a different shape.
- [ ] Apply as **one unit** — `comment_attachments` FKs reference `comments`, so
      a partial apply leaves a table pointing at a table with no `content`.
- [ ] After apply, verify the page end to end: load, insert, edit, delete,
      thread (`parent_id`), attachment upload and signed URL.

## 5. Authorization required

Production DDL. Nothing here has been applied, and no write of any kind has been
made to the database.

