-- Do not allow a caller to delete an attachment manifest while its Storage object exists.
-- The application removes the private Storage object first, then deletes metadata.
-- This prevents direct PostgREST DELETE calls from hiding a live object and
-- leaving an untracked attachment in the private bucket.

CREATE OR REPLACE FUNCTION public.prevent_message_attachment_manifest_orphan()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM storage.objects AS o
     WHERE o.bucket_id = 'message-attachments'
       AND o.name = OLD.object_path
  ) THEN
    RAISE EXCEPTION 'Remove the private Storage object before deleting its attachment manifest.'
      USING ERRCODE = '23514';
  END IF;

  RETURN OLD;
END;
$function$;

DROP TRIGGER IF EXISTS trg_prevent_message_attachment_manifest_orphan
  ON public.message_attachments;

CREATE TRIGGER trg_prevent_message_attachment_manifest_orphan
  BEFORE DELETE ON public.message_attachments
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_message_attachment_manifest_orphan();

REVOKE ALL ON FUNCTION public.prevent_message_attachment_manifest_orphan()
  FROM PUBLIC, anon, authenticated;
