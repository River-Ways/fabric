-- Harden storage object authorization for tenant isolation and private documents.
-- Documents are company data and must not be publicly readable or writable across tenants.

UPDATE storage.buckets
SET public = false
WHERE id = 'documents';

DROP POLICY IF EXISTS "documents_read_public" ON storage.objects;
DROP POLICY IF EXISTS "documents_insert_auth" ON storage.objects;
DROP POLICY IF EXISTS "documents_update_auth" ON storage.objects;
DROP POLICY IF EXISTS "documents_delete_auth" ON storage.objects;

DROP POLICY IF EXISTS "documents_business_read" ON storage.objects;
CREATE POLICY "documents_business_read" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
  );

DROP POLICY IF EXISTS "documents_business_insert" ON storage.objects;
CREATE POLICY "documents_business_insert" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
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
  );

DROP POLICY IF EXISTS "documents_business_delete" ON storage.objects;
CREATE POLICY "documents_business_delete" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'documents'
    AND split_part(name, '/', 1) IN (
      SELECT business_id::text FROM public.get_current_staff()
    )
  );

-- Avatar objects are user-owned. Remove legacy policies that allowed any
-- authenticated user to modify/delete another user's avatar by bucket alone.
DROP POLICY IF EXISTS "avatars_insert_auth" ON storage.objects;
DROP POLICY IF EXISTS "avatars_update_auth" ON storage.objects;
DROP POLICY IF EXISTS "avatars_delete_auth" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users upload avatar" ON storage.objects;
DROP POLICY IF EXISTS "Users update own avatar" ON storage.objects;

DROP POLICY IF EXISTS "avatars_insert_own" ON storage.objects;
CREATE POLICY "avatars_insert_own" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS "avatars_update_own" ON storage.objects;
CREATE POLICY "avatars_update_own" ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS "avatars_delete_own" ON storage.objects;
CREATE POLICY "avatars_delete_own" ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

COMMENT ON POLICY "documents_business_read" ON storage.objects IS 'Private company documents are readable only by authenticated staff in the object path business tenant.';
COMMENT ON POLICY "avatars_update_own" ON storage.objects IS 'Users may update only avatar objects under their own auth.uid path.';
