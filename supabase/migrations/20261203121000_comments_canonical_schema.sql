-- Batch 2a: restore the canonical `comments` schema.
--
-- Production `public.comments` has only (id, business_id, created_at) and 0 rows.
-- 038_critical_infrastructure.sql declares the canonical shape with
-- CREATE TABLE IF NOT EXISTS, so against the already-existing table it was a
-- no-op and its columns never landed. The frontend writes user_id, content,
-- entity_type, entity_id, parent_id, depth and mentions, and filters on
-- entity_type/entity_id, so comment creation and listing currently fail.
--
-- Additive only: no column is dropped, no existing row is rewritten. The table
-- is empty, so nothing can be lost.
--
-- Deliberately NOT included (Batch 2b): the sanitize/mention triggers, the
-- `files` bucket, the storage policies and comment_attachments.

ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS user_id      UUID;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS content      TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS content_html TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS entity_type  TEXT;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS entity_id    UUID;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS parent_id    UUID;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS depth        INTEGER DEFAULT 0;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS mentions     UUID[] DEFAULT '{}';
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS reactions    JSONB DEFAULT '{}';
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS is_edited    BOOLEAN DEFAULT FALSE;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS is_deleted   BOOLEAN DEFAULT FALSE;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS edited_at    TIMESTAMPTZ;
ALTER TABLE public.comments ADD COLUMN IF NOT EXISTS updated_at   TIMESTAMPTZ DEFAULT NOW();

-- Threading self-reference, matching 038. Guarded so the file is safe where the
-- constraint already exists and idempotent on re-apply.
DO $fk$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.comments'::regclass AND conname = 'comments_parent_id_fkey'
  ) THEN
    ALTER TABLE public.comments
      ADD CONSTRAINT comments_parent_id_fkey
      FOREIGN KEY (parent_id) REFERENCES public.comments(id) ON DELETE CASCADE;
  END IF;
END;
$fk$;

-- Author FK, only where auth.users is available (Supabase; the CI shim).
DO $fk_auth$
BEGIN
  IF to_regclass('auth.users') IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.comments'::regclass AND conname = 'comments_user_id_fkey'
     ) THEN
    ALTER TABLE public.comments
      ADD CONSTRAINT comments_user_id_fkey
      FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL;
  END IF;
END;
$fk_auth$;

-- The query shapes the frontend uses: filter by entity, walk threads, order by
-- recency.
CREATE INDEX IF NOT EXISTS idx_comments_entity  ON public.comments(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_comments_parent  ON public.comments(parent_id);
CREATE INDEX IF NOT EXISTS idx_comments_created ON public.comments(created_at DESC);

-- Canonical NOT NULLs, applied only when that cannot fail on existing rows.
DO $notnull$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.comments
     WHERE content IS NULL OR entity_type IS NULL OR entity_id IS NULL
  ) THEN
    ALTER TABLE public.comments ALTER COLUMN content     SET NOT NULL;
    ALTER TABLE public.comments ALTER COLUMN entity_type SET NOT NULL;
    ALTER TABLE public.comments ALTER COLUMN entity_id   SET NOT NULL;
  ELSE
    RAISE NOTICE 'comments contains rows with NULL content/entity_type/entity_id; NOT NULL left unset for manual review';
  END IF;
END;
$notnull$;

-- Mention notifications read the canonical preference column. Production has
-- `mention_notifications` and no `mentions` column; inventing a second column
-- for the same preference would let the two disagree.
CREATE OR REPLACE FUNCTION public.notify_comment_mentions()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_user_id UUID;
BEGIN
  IF COALESCE(array_length(NEW.mentions, 1), 0) = 0 THEN RETURN NEW; END IF;

  FOREACH v_user_id IN ARRAY NEW.mentions LOOP
    IF EXISTS (
      SELECT 1 FROM public.notification_preferences np
       WHERE np.user_id = v_user_id
         AND np.mention_notifications = FALSE
    ) THEN
      CONTINUE;
    END IF;

    PERFORM public.send_notification(
      v_user_id, 'mention', 'You were mentioned',
      LEFT(COALESCE(NEW.content, 'Someone mentioned you in a comment.'), 500),
      jsonb_build_object(
        'comment_id', NEW.id,
        'entity_type', NEW.entity_type,
        'entity_id', NEW.entity_id,
        'business_id', NEW.business_id
      ),
      'normal'
    );
  END LOOP;

  RETURN NEW;
END;
$$;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_attribute
     WHERE attrelid = 'public.comments'::regclass
       AND attname = ANY (ARRAY['user_id','content','entity_type','entity_id','parent_id','depth','mentions'])
       AND NOT attisdropped
    GROUP BY attrelid HAVING count(*) = 7
  ) THEN
    RAISE EXCEPTION 'comments is missing one or more canonical columns';
  END IF;
END;
$verify$;
