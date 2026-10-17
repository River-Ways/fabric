-- Keep stored export artifacts protected after role changes and business switches.
-- The previous Storage SELECT policy authorized by user-id folder alone, which
-- let the original creator mint a new signed URL even after export authority ended.
DROP POLICY IF EXISTS "Users can read own data exports" ON storage.objects;
DROP POLICY IF EXISTS data_exports_storage_read_current_authority ON storage.objects;

CREATE POLICY data_exports_storage_read_current_authority ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'data-exports'
    AND EXISTS (
      SELECT 1
      FROM public.data_exports de
      WHERE de.storage_path = name
        AND de.user_id = auth.uid()
        AND de.status = 'completed'
        AND de.business_id IS NOT NULL
        AND (
          (de.entity_type = 'all' AND public.can_export_business_data(de.business_id))
          OR
          (de.entity_type <> 'all' AND public.can_export_scoped_data(de.business_id, de.entity_type))
        )
    )
  );

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'data_exports_storage_read_current_authority'
      AND cmd = 'SELECT'
      AND COALESCE(qual, '') LIKE '%can_export_business_data%'
      AND COALESCE(qual, '') LIKE '%can_export_scoped_data%'
      AND COALESCE(qual, '') LIKE '%completed%'
  ) THEN
    RAISE EXCEPTION 'stored export downloads lack current-authority Storage SELECT policy';
  END IF;
END
$verify$;
