-- Repair tables whose canonical columns were never created because an earlier
-- migration created the table first.
--
-- Root cause (verified against the live database, 2026-10-08)
-- -----------------------------------------------------------
-- The chain declares several tables more than once with
-- `CREATE TABLE IF NOT EXISTS`. The first file to run wins; every later
-- definition is a silent skip, so the columns only that later file lists never
-- land. Nothing recorded that the definition was ignored, so tsc, lint, the
-- schema-drift checker and the unit suite were all blind to it.
--
-- Three tables are affected, and the consequence is user-visible:
--
--   comments               created by 038 (canonical). Live rows carry only
--                          id/business_id/created_at, so CommentsAndTimeline.tsx
--                          cannot read content/entity_type/entity_id and cannot
--                          insert. Comments are non-functional in production.
--   activity_timeline      same shape of problem; the timeline tab cannot load.
--   notification_preferences  created by 013 (canonical). The Notifications page
--                          writes 24 in_app_*/email_*/sms_* columns that exist in
--                          no table, so "Save preferences" fails on every attempt
--                          with a PostgREST 42703. It also cannot read back
--                          (select * errors on the missing projection).
--
-- Two further objects depend on those repairs and are therefore also created
-- here, because they cannot exist until the columns do:
--
--   comment_attachments    declared by 20261008103000, which could not apply
--                          because its trigger body references
--                          notification_preferences.mentions.
--   files bucket           declared by the same file; still absent live.
--
-- This migration is additive and idempotent. It never drops a table, never
-- renames a column, and never invents values to satisfy a constraint: a NOT NULL
-- is applied only when no existing row would violate it. A final assertion block
-- raises if the canonical shape still cannot be reached, so a future environment
-- fails loudly instead of silently shipping a half-built table.

-- ============================================================
-- 1. comments — restore the canonical 038 shape
-- ============================================================
ALTER TABLE public.comments
  ADD COLUMN IF NOT EXISTS user_id      UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS content      TEXT,
  ADD COLUMN IF NOT EXISTS content_html TEXT,
  ADD COLUMN IF NOT EXISTS entity_type  TEXT,
  ADD COLUMN IF NOT EXISTS entity_id    UUID,
  ADD COLUMN IF NOT EXISTS depth        INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS mentions     UUID[] DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS reactions    JSONB DEFAULT '{}',
  ADD COLUMN IF NOT EXISTS is_edited    BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS is_deleted   BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS edited_at    TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS updated_at   TIMESTAMPTZ DEFAULT NOW();

-- Self-referencing parent for threading. Added separately so the FK target
-- (comments.id) is unambiguous in the same statement batch.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'comments' AND column_name = 'parent_id'
  ) THEN
    ALTER TABLE public.comments
      ADD COLUMN parent_id UUID REFERENCES public.comments(id) ON DELETE CASCADE;
  END IF;
END $$;

-- Constrain only when doing so cannot fail on existing data.
DO $$
DECLARE v_offenders BIGINT;
BEGIN
  SELECT count(*) INTO v_offenders
    FROM public.comments
   WHERE content IS NULL OR entity_type IS NULL OR entity_id IS NULL;

  IF v_offenders = 0 THEN
    ALTER TABLE public.comments ALTER COLUMN content     SET NOT NULL;
    ALTER TABLE public.comments ALTER COLUMN entity_type SET NOT NULL;
    ALTER TABLE public.comments ALTER COLUMN entity_id   SET NOT NULL;
  ELSE
    RAISE NOTICE
      'comments: % pre-existing row(s) lack content/entity_type/entity_id; columns left nullable rather than inventing values',
      v_offenders;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_comments_entity    ON public.comments(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_comments_parent    ON public.comments(parent_id);
CREATE INDEX IF NOT EXISTS idx_comments_created   ON public.comments(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_comments_business  ON public.comments(business_id);

ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;

-- Re-key on get_current_staff() (the canonical tenant helper, 001). The 038
-- policies used an inline `staff WHERE user_id = auth.uid()` subquery, which
-- predates the 080 rewrite and is inconsistent with every other table.
DROP POLICY IF EXISTS "Business staff can view comments"      ON public.comments;
DROP POLICY IF EXISTS "Business staff can manage own comments" ON public.comments;
DROP POLICY IF EXISTS comments_read                            ON public.comments;
DROP POLICY IF EXISTS comments_insert                          ON public.comments;
DROP POLICY IF EXISTS comments_update                          ON public.comments;
DROP POLICY IF EXISTS comments_delete                          ON public.comments;

DROP POLICY IF EXISTS comments_read ON public.comments;
CREATE POLICY comments_read ON public.comments FOR SELECT TO authenticated
USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS comments_insert ON public.comments;
CREATE POLICY comments_insert ON public.comments FOR INSERT TO authenticated
WITH CHECK (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND user_id = auth.uid()
);

-- Authors may edit their own comment; the tenant check keeps a stale author row
-- from writing into a business they no longer belong to.
DROP POLICY IF EXISTS comments_update ON public.comments;
CREATE POLICY comments_update ON public.comments FOR UPDATE TO authenticated
USING (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND user_id = auth.uid()
)
WITH CHECK (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND user_id = auth.uid()
);

DROP POLICY IF EXISTS comments_delete ON public.comments;
CREATE POLICY comments_delete ON public.comments FOR DELETE TO authenticated
USING (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND user_id = auth.uid()
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.comments TO authenticated;

-- ============================================================
-- 2. activity_timeline — restore the canonical 038 shape
-- ============================================================
ALTER TABLE public.activity_timeline
  ADD COLUMN IF NOT EXISTS entity_type          TEXT,
  ADD COLUMN IF NOT EXISTS entity_id            UUID,
  ADD COLUMN IF NOT EXISTS activity_type        TEXT,
  ADD COLUMN IF NOT EXISTS title                TEXT,
  ADD COLUMN IF NOT EXISTS description          TEXT,
  ADD COLUMN IF NOT EXISTS user_id              UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS user_name            TEXT,
  ADD COLUMN IF NOT EXISTS content              TEXT,
  ADD COLUMN IF NOT EXISTS is_internal          BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS related_entity_type  TEXT,
  ADD COLUMN IF NOT EXISTS related_entity_id    UUID,
  ADD COLUMN IF NOT EXISTS attachments          JSONB DEFAULT '[]',
  ADD COLUMN IF NOT EXISTS metadata             JSONB DEFAULT '{}';

DO $$
DECLARE v_offenders BIGINT;
BEGIN
  SELECT count(*) INTO v_offenders
    FROM public.activity_timeline
   WHERE entity_type IS NULL OR entity_id IS NULL
      OR activity_type IS NULL OR title IS NULL;

  IF v_offenders = 0 THEN
    ALTER TABLE public.activity_timeline ALTER COLUMN entity_type   SET NOT NULL;
    ALTER TABLE public.activity_timeline ALTER COLUMN entity_id     SET NOT NULL;
    ALTER TABLE public.activity_timeline ALTER COLUMN activity_type SET NOT NULL;
    ALTER TABLE public.activity_timeline ALTER COLUMN title         SET NOT NULL;
  ELSE
    RAISE NOTICE
      'activity_timeline: % pre-existing row(s) lack entity_type/entity_id/activity_type/title; columns left nullable rather than inventing values',
      v_offenders;
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_timeline_entity  ON public.activity_timeline(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_timeline_created ON public.activity_timeline(created_at DESC);

ALTER TABLE public.activity_timeline ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Business staff can view timeline"    ON public.activity_timeline;
DROP POLICY IF EXISTS "Business staff can add to timeline"  ON public.activity_timeline;
DROP POLICY IF EXISTS activity_timeline_read                ON public.activity_timeline;
DROP POLICY IF EXISTS activity_timeline_insert              ON public.activity_timeline;

DROP POLICY IF EXISTS activity_timeline_read ON public.activity_timeline;
CREATE POLICY activity_timeline_read ON public.activity_timeline FOR SELECT TO authenticated
USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS activity_timeline_insert ON public.activity_timeline;
CREATE POLICY activity_timeline_insert ON public.activity_timeline FOR INSERT TO authenticated
WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));

GRANT SELECT, INSERT ON public.activity_timeline TO authenticated;

-- ============================================================
-- 3. notification_preferences — add the columns the product writes
-- ============================================================
-- 013 created this table first, so 036's and 040's definitions were both
-- skipped. The Notifications page writes the 036 vocabulary, so those are the
-- columns the product needs. Defaults mirror the page's defaultPreferences so a
-- row created by any other path (the create_default_notification_preferences
-- RPC) behaves the same as one the page creates.
ALTER TABLE public.notification_preferences
  ADD COLUMN IF NOT EXISTS in_app_onboarding    BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_tasks         BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_payments      BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_reminders     BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_marketing     BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS in_app_social        BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS in_app_system        BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_onboarding     BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_tasks          BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_payments       BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_reminders      BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_marketing      BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS email_weekly_digest  BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_monthly_report BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_feature_updates BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS email_tips_tricks    BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_promotions     BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_onboarding       BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_tasks            BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_payments         BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS sms_reminders        BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS sms_marketing        BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS sms_security         BOOLEAN DEFAULT TRUE,
  -- Read by notify_comment_mentions below. TRUE means "tell me about mentions".
  ADD COLUMN IF NOT EXISTS mentions             BOOLEAN DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS timezone             TEXT DEFAULT 'UTC',
  ADD COLUMN IF NOT EXISTS created_at           TIMESTAMPTZ DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at           TIMESTAMPTZ DEFAULT NOW();

-- The page upserts with onConflict: 'user_id', which needs a unique constraint
-- on that column to be inferable by PostgREST.
CREATE UNIQUE INDEX IF NOT EXISTS notification_preferences_user_id_key
  ON public.notification_preferences(user_id);

ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notification_preferences_own        ON public.notification_preferences;
DROP POLICY IF EXISTS notification_preferences_own_insert ON public.notification_preferences;
DROP POLICY IF EXISTS notification_preferences_own_update ON public.notification_preferences;

-- Preferences are per auth user, not per business, so the boundary is the row's
-- own user_id rather than the tenant helper.
DROP POLICY IF EXISTS notification_preferences_own ON public.notification_preferences;
CREATE POLICY notification_preferences_own ON public.notification_preferences
  FOR SELECT TO authenticated USING (user_id = auth.uid());

DROP POLICY IF EXISTS notification_preferences_own_insert ON public.notification_preferences;
CREATE POLICY notification_preferences_own_insert ON public.notification_preferences
  FOR INSERT TO authenticated WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS notification_preferences_own_update ON public.notification_preferences;
CREATE POLICY notification_preferences_own_update ON public.notification_preferences
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

GRANT SELECT, INSERT, UPDATE ON public.notification_preferences TO authenticated;

-- ============================================================
-- 4. comment_attachments — now that its dependencies exist
-- ============================================================
CREATE TABLE IF NOT EXISTS public.comment_attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  comment_id UUID NOT NULL REFERENCES public.comments(id) ON DELETE CASCADE,
  file_id UUID NOT NULL REFERENCES public.file_attachments(id) ON DELETE CASCADE,
  created_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(comment_id, file_id)
);
CREATE INDEX IF NOT EXISTS idx_comment_attachments_comment  ON public.comment_attachments(comment_id);
CREATE INDEX IF NOT EXISTS idx_comment_attachments_business ON public.comment_attachments(business_id);
ALTER TABLE public.comment_attachments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "comment_attachments_read"   ON public.comment_attachments;
DROP POLICY IF EXISTS "comment_attachments_insert" ON public.comment_attachments;
DROP POLICY IF EXISTS "comment_attachments_delete" ON public.comment_attachments;

DROP POLICY IF EXISTS "comment_attachments_read" ON public.comment_attachments;
CREATE POLICY "comment_attachments_read" ON public.comment_attachments FOR SELECT TO authenticated
USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "comment_attachments_insert" ON public.comment_attachments;
CREATE POLICY "comment_attachments_insert" ON public.comment_attachments FOR INSERT TO authenticated
WITH CHECK (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND comment_id IN (SELECT c.id FROM public.comments c WHERE c.business_id = comment_attachments.business_id)
  AND file_id IN (SELECT f.id FROM public.file_attachments f WHERE f.business_id = comment_attachments.business_id)
);

DROP POLICY IF EXISTS "comment_attachments_delete" ON public.comment_attachments;
CREATE POLICY "comment_attachments_delete" ON public.comment_attachments FOR DELETE TO authenticated
USING (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND created_by = (SELECT id FROM public.staff WHERE user_id = auth.uid())
);

GRANT SELECT, INSERT, DELETE ON public.comment_attachments TO authenticated;

-- ============================================================
-- 5. files bucket — private, business-scoped by path prefix
-- ============================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('files', 'files', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "files_comment_read"   ON storage.objects;
CREATE POLICY "files_comment_read" ON storage.objects FOR SELECT TO authenticated
USING (bucket_id = 'files' AND EXISTS (
  SELECT 1 FROM public.get_current_staff() cs WHERE split_part(name, '/', 1) = cs.business_id::text
));

DROP POLICY IF EXISTS "files_comment_insert" ON storage.objects;
CREATE POLICY "files_comment_insert" ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'files' AND EXISTS (
  SELECT 1 FROM public.get_current_staff() cs WHERE split_part(name, '/', 1) = cs.business_id::text
));

DROP POLICY IF EXISTS "files_comment_update" ON storage.objects;
CREATE POLICY "files_comment_update" ON storage.objects FOR UPDATE TO authenticated
USING (bucket_id = 'files' AND EXISTS (
  SELECT 1 FROM public.get_current_staff() cs WHERE split_part(name, '/', 1) = cs.business_id::text
));

DROP POLICY IF EXISTS "files_comment_delete" ON storage.objects;
CREATE POLICY "files_comment_delete" ON storage.objects FOR DELETE TO authenticated
USING (bucket_id = 'files' AND EXISTS (
  SELECT 1 FROM public.get_current_staff() cs WHERE split_part(name, '/', 1) = cs.business_id::text
));

-- ============================================================
-- 6. Mention handling — sanitize on write, notify on insert
-- ============================================================
-- These two functions are also declared in
-- 20261008103000_comment_attachments_and_mention_notifications.sql. They are
-- repeated verbatim here on purpose: that file cannot apply against a database
-- whose comments/notification_preferences are still shadowed, which is exactly
-- the state this migration repairs. Repeating an idempotent CREATE OR REPLACE
-- makes both paths converge on one end state instead of leaving the repair
-- dependent on a file that already failed.
-- tests/database/10_shadowed_schema_contract.sql asserts the two definitions
-- stay byte-identical so this cannot drift into two behaviours.
CREATE OR REPLACE FUNCTION public.sanitize_comment_mentions()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  NEW.mentions := ARRAY(
    SELECT s.user_id FROM public.staff s
    WHERE s.business_id = NEW.business_id
      AND s.user_id = ANY(COALESCE(NEW.mentions, '{}'::uuid[]))
      AND s.user_id <> NEW.user_id
  );
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_sanitize_comment_mentions ON public.comments;
CREATE TRIGGER trg_sanitize_comment_mentions BEFORE INSERT OR UPDATE OF mentions ON public.comments
FOR EACH ROW EXECUTE FUNCTION public.sanitize_comment_mentions();

CREATE OR REPLACE FUNCTION public.notify_comment_mentions()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_user_id UUID;
BEGIN
  IF COALESCE(array_length(NEW.mentions, 1), 0) = 0 THEN RETURN NEW; END IF;
  FOREACH v_user_id IN ARRAY NEW.mentions LOOP
    IF EXISTS (SELECT 1 FROM public.notification_preferences np WHERE np.user_id = v_user_id AND np.mentions = FALSE) THEN
      CONTINUE;
    END IF;
    PERFORM public.send_notification(
      v_user_id, 'mention', 'You were mentioned',
      LEFT(COALESCE(NEW.content, 'Someone mentioned you in a comment.'), 500),
      jsonb_build_object('comment_id', NEW.id, 'entity_type', NEW.entity_type, 'entity_id', NEW.entity_id, 'business_id', NEW.business_id),
      'normal'
    );
  END LOOP;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_notify_comment_mentions ON public.comments;
CREATE TRIGGER trg_notify_comment_mentions AFTER INSERT ON public.comments
FOR EACH ROW EXECUTE FUNCTION public.notify_comment_mentions();

-- ============================================================
-- 7. Assert the canonical shape was actually reached
-- ============================================================
-- Without this, a database that cannot be repaired would apply "successfully"
-- and the comment/notification surfaces would fail at runtime exactly as they
-- did before. Fail at deploy time instead.
DO $$
DECLARE
  v_missing TEXT[] := ARRAY[]::TEXT[];
  v_required RECORD;
BEGIN
  FOR v_required IN
    SELECT * FROM (VALUES
      ('comments', 'content'), ('comments', 'entity_type'), ('comments', 'entity_id'),
      ('comments', 'user_id'), ('comments', 'mentions'), ('comments', 'updated_at'),
      ('activity_timeline', 'entity_type'), ('activity_timeline', 'entity_id'),
      ('activity_timeline', 'activity_type'), ('activity_timeline', 'title'),
      ('notification_preferences', 'in_app_tasks'),
      ('notification_preferences', 'email_tasks'),
      ('notification_preferences', 'sms_security'),
      ('notification_preferences', 'mentions'),
      ('comment_attachments', 'comment_id'),
      ('comment_attachments', 'file_id')
    ) AS t(tbl, col)
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
       WHERE table_schema = 'public'
         AND table_name = v_required.tbl
         AND column_name = v_required.col
    ) THEN
      v_missing := v_missing || (v_required.tbl || '.' || v_required.col);
    END IF;
  END LOOP;

  IF array_length(v_missing, 1) > 0 THEN
    RAISE EXCEPTION 'shadowed schema repair incomplete; still missing: %', array_to_string(v_missing, ', ');
  END IF;
END $$;
