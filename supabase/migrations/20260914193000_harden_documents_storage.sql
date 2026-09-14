-- Company documents contain potentially sensitive business information.
-- The legacy bucket was public and allowed any authenticated user to write/update/delete
-- any object. Make it private and bind every object to the caller's business.

UPDATE storage.buckets
SET public = FALSE
WHERE id = 'documents';

DROP POLICY IF EXISTS "documents_read_public" ON storage.objects;
DROP POLICY IF EXISTS "documents_insert_auth" ON storage.objects;
DROP POLICY IF EXISTS "documents_update_auth" ON storage.objects;
DROP POLICY IF EXISTS "documents_delete_auth" ON storage.objects;
DROP POLICY IF EXISTS "documents_business_read" ON storage.objects;
DROP POLICY IF EXISTS "documents_business_insert" ON storage.objects;
DROP POLICY IF EXISTS "documents_business_update" ON storage.objects;
DROP POLICY IF EXISTS "documents_business_delete" ON storage.objects;

CREATE POLICY "documents_business_read" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text
      FROM public.get_current_staff() cs
    )
  );

CREATE POLICY "documents_business_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text
      FROM public.get_current_staff() cs
    )
  );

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
  );

CREATE POLICY "documents_business_delete" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT cs.business_id::text
      FROM public.get_current_staff() cs
    )
  );

-- Anonymous clients must never be able to access company documents.
REVOKE ALL ON storage.objects FROM anon;
