-- Bind each attachment manifest to the exact Storage object UUID.
-- A valid channel/uploader path is not sufficient if it points at a different object.

DROP POLICY IF EXISTS message_attachments_insert ON public.message_attachments;
CREATE POLICY message_attachments_insert
  ON public.message_attachments
  FOR INSERT TO authenticated
  WITH CHECK (
    uploader_staff_id IN (SELECT id FROM public.get_current_staff())
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
    AND object_path = channel_id::text || '/' || uploader_staff_id::text || '/' || id::text
    AND object_path ~ (
      '^' || channel_id::text || '/' || uploader_staff_id::text ||
      '/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    )
    AND EXISTS (
      SELECT 1
        FROM public.channels c
       WHERE c.id = channel_id
         AND c.business_id = message_attachments.business_id
    )
  );
