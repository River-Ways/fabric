-- ASAL-5 security surface closure.
-- Paystack plan mappings are service-only.
ALTER TABLE public.paystack_plan_mappings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "asal5_deny_direct_paystack_plan_mapping" ON public.paystack_plan_mappings;
CREATE POLICY "asal5_deny_direct_paystack_plan_mapping"
  ON public.paystack_plan_mappings
  AS RESTRICTIVE
  FOR ALL
  TO anon, authenticated
  USING (false)
  WITH CHECK (false);

-- Meeting captures must be private and bounded.
UPDATE storage.buckets
SET public = false,
    file_size_limit = 52428800,
    allowed_mime_types = ARRAY[
      'audio/mpeg','audio/mp4','audio/wav','audio/webm',
      'video/mp4','video/webm'
    ]::text[]
WHERE id = 'meeting-captures';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM storage.buckets
    WHERE id='meeting-captures'
      AND public=false
      AND file_size_limit=52428800
      AND allowed_mime_types @> ARRAY['video/mp4','video/webm']::text[]
  ) THEN
    RAISE EXCEPTION 'ASAL-5 meeting-captures hardening did not apply';
  END IF;
END $$;
