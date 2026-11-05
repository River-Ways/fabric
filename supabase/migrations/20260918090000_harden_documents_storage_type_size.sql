-- Constrain documents-bucket uploads by type and size.
--
-- The `documents` bucket is private and tenant-path bound by the policies in
-- 20260914175438, but the insert/update policies accepted ANY file type and
-- size. That let a tenant store executable payloads or arbitrarily large
-- objects in company storage, and left the bucket without the type/size
-- guarantees the storage security audit requires.
--
-- storage.objects exposes the uploader-declared mimetype and size in metadata,
-- so the bounds live on the policy itself. The MIME list mirrors the document
-- formats the app actually accepts; unknown types are rejected rather than
-- silently allowed.

DROP POLICY IF EXISTS "documents_business_insert" ON storage.objects;
DROP POLICY IF EXISTS "documents_business_update" ON storage.objects;

DROP POLICY IF EXISTS "documents_business_insert" ON storage.objects;
CREATE POLICY "documents_business_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
    AND lower(coalesce(metadata->>'mimetype', '')) IN (
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'application/vnd.oasis.opendocument.text',
      'application/vnd.oasis.opendocument.spreadsheet',
      'application/rtf',
      'text/plain',
      'text/csv',
      'text/markdown',
      'application/json',
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/gif',
      'image/tiff',
      'image/svg+xml'
    )
    AND (metadata->>'size')::bigint BETWEEN 0 AND 26214400
  );

DROP POLICY IF EXISTS "documents_business_update" ON storage.objects;
CREATE POLICY "documents_business_update" ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
  )
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
    AND lower(coalesce(metadata->>'mimetype', '')) IN (
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'application/vnd.oasis.opendocument.text',
      'application/vnd.oasis.opendocument.spreadsheet',
      'application/rtf',
      'text/plain',
      'text/csv',
      'text/markdown',
      'application/json',
      'image/png',
      'image/jpeg',
      'image/webp',
      'image/gif',
      'image/tiff',
      'image/svg+xml'
    )
    AND (metadata->>'size')::bigint BETWEEN 0 AND 26214400
  );

-- Company documents are company data: large-object reads must be authorized, so
-- a public URL into the private bucket can never be used to retrieve a file.
-- `documents_business_read` already covers authenticated reads; this revokes the
-- anonymous SELECT that a public URL would rely on.
DROP POLICY IF EXISTS "documents_public_read" ON storage.objects;