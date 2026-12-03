-- Rollback for 20261203121000_comments_canonical_schema.sql (Batch 2a).
--
-- DESTRUCTIVE ONCE COMMENTS EXIST. Dropping the added columns discards the
-- comment text, threading and mentions that users have written.
--
-- Two distinct situations:
--
--   A. No comments have been written since 2a. Rollback is safe and this file
--      performs it.
--   B. Comments exist. This file refuses to run and names the row count. At that
--      point a FORWARD repair is the correct move: keep the columns, fix
--      whatever is wrong with a new migration. Do not delete user data to undo
--      a schema change.
--
-- Run with --single-transaction so a partial drop cannot occur:
--   psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 --single-transaction -f <this file>

DO $guard$
DECLARE
  n bigint;
BEGIN
  SELECT count(*) INTO n
    FROM public.comments
   WHERE content IS NOT NULL
      OR entity_type IS NOT NULL
      OR entity_id IS NOT NULL
      OR mentions IS NOT NULL;

  IF n > 0 THEN
    RAISE EXCEPTION
      'refusing to roll back 2a: % comment row(s) hold user data. Dropping the added columns would destroy it. Perform a forward repair instead.',
      n;
  END IF;
END;
$guard$;

DROP INDEX IF EXISTS idx_comments_entity;
DROP INDEX IF EXISTS idx_comments_parent;
DROP INDEX IF EXISTS idx_comments_created;

ALTER TABLE public.comments DROP CONSTRAINT IF EXISTS comments_parent_id_fkey;
ALTER TABLE public.comments DROP CONSTRAINT IF EXISTS comments_user_id_fkey;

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

-- notify_comment_mentions is left in place: it is inert without the trigger
-- (created in 2b) and recreating it later is harmless.
