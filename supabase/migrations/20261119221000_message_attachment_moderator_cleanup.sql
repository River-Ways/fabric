-- Allow channel moderators to clean up attachments when they delete messages.
-- Access remains tenant- and channel-scoped. Ordinary members can delete only
-- their own uploads; owner/admin/manager can delete objects and metadata in
-- channels they can access.

DROP POLICY IF EXISTS message_attachments_delete ON public.message_attachments;
CREATE POLICY message_attachments_delete
  ON public.message_attachments
  FOR DELETE TO authenticated
  USING (
    public.can_access_channel(channel_id)
    AND (
      uploader_staff_id IN (SELECT id FROM public.get_current_staff())
      OR EXISTS (
        SELECT 1
          FROM public.get_current_staff() current_staff
         WHERE current_staff.business_id = message_attachments.business_id
           AND current_staff.role IN ('owner', 'admin', 'manager')
      )
    )
  );

DROP POLICY IF EXISTS message_attachment_objects_delete ON storage.objects;
CREATE POLICY message_attachment_objects_delete
  ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}/[0-9a-fA-F-]{36}$'
    AND (
      split_part(name, '/', 2)::uuid IN (SELECT id FROM public.get_current_staff())
      OR EXISTS (
        SELECT 1
          FROM public.get_current_staff() current_staff
         WHERE current_staff.business_id = (
           SELECT c.business_id
             FROM public.channels c
            WHERE c.id = split_part(name, '/', 1)::uuid
         )
           AND current_staff.role IN ('owner', 'admin', 'manager')
      )
    )
    AND public.can_access_channel(split_part(name, '/', 1)::uuid)
  );
