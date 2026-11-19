-- Reject malformed attachment object paths before UUID conversion.
-- CASE guards every cast so malformed names fail closed without raising cast errors.

DROP POLICY IF EXISTS message_attachments_insert ON public.message_attachments;
CREATE POLICY message_attachments_insert
  ON public.message_attachments
  FOR INSERT TO authenticated
  WITH CHECK (
    uploader_staff_id IN (SELECT id FROM public.get_current_staff())
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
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

DROP POLICY IF EXISTS message_attachment_objects_select ON storage.objects;
CREATE POLICY message_attachment_objects_select
  ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND CASE
      WHEN split_part(name, '/', 1) ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      THEN public.can_access_channel(split_part(name, '/', 1)::uuid)
      ELSE false
    END
  );

DROP POLICY IF EXISTS message_attachment_objects_insert ON storage.objects;
CREATE POLICY message_attachment_objects_insert
  ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND CASE
      WHEN split_part(name, '/', 1) ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       AND split_part(name, '/', 2) ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      THEN split_part(name, '/', 2)::uuid IN (SELECT id FROM public.get_current_staff())
       AND public.can_access_channel(split_part(name, '/', 1)::uuid)
      ELSE false
    END
  );

DROP POLICY IF EXISTS message_attachment_objects_delete ON storage.objects;
CREATE POLICY message_attachment_objects_delete
  ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'message-attachments'
    AND name ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND CASE
      WHEN split_part(name, '/', 1) ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       AND split_part(name, '/', 2) ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
      THEN (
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
      ELSE false
    END
  );
