-- Replacements must remain tenant-bound and satisfy the same upload limits.

DROP POLICY IF EXISTS "documents_business_update" ON storage.objects;

CREATE POLICY "documents_business_update" ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text
      FROM public.get_current_staff() cs
    )
  )
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text
      FROM public.get_current_staff() cs
    )
    AND (metadata->>'mimetype') IN (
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
      'image/webp'
    )
    AND (metadata->>'size') ~ '^[0-9]+$'
    AND (metadata->>'size')::bigint <= 26214400
  );
