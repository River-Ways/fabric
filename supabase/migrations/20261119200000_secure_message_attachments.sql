-- Private, channel-scoped attachments for Avenize Connect.
-- Object paths are <channel UUID>/<uploader staff UUID>/<object UUID>.
-- Never reuse the public company-documents bucket for message content.

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'message-attachments',
  'message-attachments',
  false,
  20971520,
  ARRAY[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'text/plain',
    'text/csv',
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'audio/mpeg',
    'audio/mp4',
    'audio/ogg',
    'video/mp4',
    'video/webm'
  ]::text[]
)
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE TABLE IF NOT EXISTS public.message_attachments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  channel_id uuid NOT NULL REFERENCES public.channels(id) ON DELETE CASCADE,
  message_id uuid REFERENCES public.messages(id) ON DELETE SET NULL,
  uploader_staff_id uuid NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  object_path text NOT NULL UNIQUE,
  file_name text NOT NULL,
  mime_type text NOT NULL,
  size_bytes bigint NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 20971520),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT message_attachments_safe_name CHECK (
    file_name <> '' AND length(file_name) <= 255
  ),
  CONSTRAINT message_attachments_safe_mime CHECK (
    mime_type IN (
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'text/plain',
      'text/csv',
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/gif',
      'audio/mpeg',
      'audio/mp4',
      'audio/ogg',
      'video/mp4',
      'video/webm'
    )
  )
);

CREATE INDEX IF NOT EXISTS message_attachments_message_idx
  ON public.message_attachments(message_id, created_at);

ALTER TABLE public.message_attachments ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.message_attachments TO authenticated;

DROP POLICY IF EXISTS message_attachments_select ON public.message_attachments;
CREATE POLICY message_attachments_select
  ON public.message_attachments
  FOR SELECT TO authenticated
  USING (
    business_id IN (SELECT business_id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
  );

DROP POLICY IF EXISTS message_attachments_insert ON public.message_attachments;
CREATE POLICY message_attachments_insert
  ON public.message_attachments
  FOR INSERT TO authenticated
  WITH CHECK (
    uploader_staff_id IN (SELECT id FROM public.get_current_staff())
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
    AND object_path ~ (
      '^' || channel_id::text || '/' || uploader_staff_id::text || '/[0-9a-fA-F-]{36}$'
    )
    AND EXISTS (
      SELECT 1
        FROM public.channels c
       WHERE c.id = channel_id
         AND c.business_id = message_attachments.business_id
    )
  );

DROP POLICY IF EXISTS message_attachments_delete ON public.message_attachments;
CREATE POLICY message_attachments_delete
  ON public.message_attachments
  FOR DELETE TO authenticated
  USING (
    uploader_staff_id IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
  );

DROP POLICY IF EXISTS message_attachment_objects_select ON storage.objects;
CREATE POLICY message_attachment_objects_select
  ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}$'
    AND public.can_access_channel(split_part(name, '/', 1)::uuid)
  );

DROP POLICY IF EXISTS message_attachment_objects_insert ON storage.objects;
CREATE POLICY message_attachment_objects_insert
  ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}$'
    AND split_part(name, '/', 2)::uuid IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(split_part(name, '/', 1)::uuid)
  );

DROP POLICY IF EXISTS message_attachment_objects_delete ON storage.objects;
CREATE POLICY message_attachment_objects_delete
  ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}$'
    AND split_part(name, '/', 2)::uuid IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(split_part(name, '/', 1)::uuid)
  );

-- Bind metadata to the actual message channel and uploader. A client cannot
-- attach an object to a message in another channel or claim another uploader.
CREATE OR REPLACE FUNCTION public.enforce_message_attachment_link()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_message_channel uuid;
  v_message_sender uuid;
BEGIN
  IF NEW.message_id IS NOT NULL THEN
    SELECT m.channel_id, m.sender_id
      INTO v_message_channel, v_message_sender
      FROM public.messages m
     WHERE m.id = NEW.message_id;

    IF NOT FOUND
       OR v_message_channel IS DISTINCT FROM NEW.channel_id
       OR v_message_sender IS DISTINCT FROM NEW.uploader_staff_id THEN
      RAISE EXCEPTION 'Attachment must belong to the sender and channel of its message.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_enforce_message_attachment_link ON public.message_attachments;
CREATE TRIGGER trg_enforce_message_attachment_link
  BEFORE INSERT OR UPDATE OF message_id, channel_id, uploader_staff_id
  ON public.message_attachments
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_message_attachment_link();

REVOKE ALL ON FUNCTION public.enforce_message_attachment_link() FROM PUBLIC, anon, authenticated;
