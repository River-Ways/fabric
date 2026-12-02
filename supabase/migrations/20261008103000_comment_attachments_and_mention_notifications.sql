-- 20261008103000_comment_attachments_and_mention_notifications.sql
-- Compose existing files and notifications into the comment primitive.

INSERT INTO storage.buckets (id, name, public)
VALUES ('files', 'files', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "files_comment_read" ON storage.objects;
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

CREATE TABLE IF NOT EXISTS public.comment_attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  comment_id UUID NOT NULL REFERENCES public.comments(id) ON DELETE CASCADE,
  file_id UUID NOT NULL REFERENCES public.file_attachments(id) ON DELETE CASCADE,
  created_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(comment_id, file_id)
);
CREATE INDEX IF NOT EXISTS idx_comment_attachments_comment ON public.comment_attachments(comment_id);
CREATE INDEX IF NOT EXISTS idx_comment_attachments_business ON public.comment_attachments(business_id);
ALTER TABLE public.comment_attachments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "comment_attachments_read" ON public.comment_attachments;
CREATE POLICY "comment_attachments_read" ON public.comment_attachments FOR SELECT
USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "comment_attachments_insert" ON public.comment_attachments;
CREATE POLICY "comment_attachments_insert" ON public.comment_attachments FOR INSERT
WITH CHECK (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND comment_id IN (SELECT c.id FROM public.comments c WHERE c.business_id = comment_attachments.business_id)
  AND file_id IN (SELECT f.id FROM public.file_attachments f WHERE f.business_id = comment_attachments.business_id)
);

DROP POLICY IF EXISTS "comment_attachments_delete" ON public.comment_attachments;
CREATE POLICY "comment_attachments_delete" ON public.comment_attachments FOR DELETE
USING (
  business_id IN (SELECT business_id FROM public.get_current_staff())
  AND created_by = (SELECT id FROM public.staff WHERE user_id = auth.uid())
);

CREATE OR REPLACE FUNCTION public.sanitize_comment_mentions()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  -- DISTINCT: one notification per mentioned person, however often they appear.
  -- COALESCE(active, true): a deactivated staff row must not keep receiving
  -- mention notifications; NULL (legacy rows) stays treated as active.
  NEW.mentions := ARRAY(
    SELECT DISTINCT s.user_id FROM public.staff s
    WHERE s.business_id = NEW.business_id
      AND s.user_id = ANY(COALESCE(NEW.mentions, '{}'::uuid[]))
      AND s.user_id <> NEW.user_id
      AND COALESCE(s.active, true)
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

-- Trigger functions only. PostgreSQL refuses to invoke a trigger-returning
-- function outside a trigger, so this is defence in depth, not the boundary.
REVOKE EXECUTE ON FUNCTION public.sanitize_comment_mentions() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.notify_comment_mentions() FROM PUBLIC, anon, authenticated;
