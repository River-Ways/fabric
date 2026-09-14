-- Defense in depth for company document uploads. Storage metadata is client-supplied,
-- so this is not a substitute for server-side content inspection, but it prevents
-- oversized and obviously unsupported uploads through the public client API.

DROP POLICY IF EXISTS "documents_business_insert" ON storage.objects;

CREATE POLICY "documents_business_insert" ON storage.objects
  FOR INSERT TO authenticated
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
