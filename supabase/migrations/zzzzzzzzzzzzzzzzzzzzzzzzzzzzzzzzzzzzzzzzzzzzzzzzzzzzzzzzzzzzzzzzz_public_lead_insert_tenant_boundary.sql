-- Public lead capture must never let an anonymous caller inject records
-- into an arbitrary customer's tenant. The public website captures platform
-- leads (business_id NULL); authenticated CRM members may create leads only
-- inside their own business. Service-role writers continue to bypass RLS.
BEGIN;

DROP POLICY IF EXISTS "Anyone can create leads" ON public.leads;
DROP POLICY IF EXISTS leads_public_insert ON public.leads;
DROP POLICY IF EXISTS leads_public_platform_insert ON public.leads;
DROP POLICY IF EXISTS leads_authenticated_business_insert ON public.leads;

CREATE POLICY leads_public_platform_insert
  ON public.leads
  FOR INSERT
  TO anon
  WITH CHECK (business_id IS NULL);

CREATE POLICY leads_authenticated_business_insert
  ON public.leads
  FOR INSERT
  TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
  );

-- Reassert the intended table privileges as well as the row policies:
-- authenticated CRM members retain CRUD (RLS scopes rows); anon gets INSERT
-- only, and the INSERT policy above limits it to platform-level leads.
REVOKE ALL ON TABLE public.leads FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.leads TO authenticated;
GRANT INSERT ON TABLE public.leads TO anon;
GRANT ALL ON TABLE public.leads TO service_role;

DO $assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leads'
      AND policyname = 'leads_public_platform_insert'
      AND roles @> ARRAY['anon']::name[]
  ) THEN
    RAISE EXCEPTION 'public platform lead insert policy was not installed';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leads'
      AND policyname = 'leads_authenticated_business_insert'
      AND roles @> ARRAY['authenticated']::name[]
  ) THEN
    RAISE EXCEPTION 'authenticated business lead insert policy was not installed';
  END IF;
END
$assert$;

COMMIT;
