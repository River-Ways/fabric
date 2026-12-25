-- Public lead intake tenant boundary.
--
-- Public callers submit a business slug, never a business_id. The SECURITY
-- DEFINER function resolves the slug and creates the lead in one transaction.
-- Authenticated staff retain direct INSERT for the internal CSV workflow, but
-- only while they have an active membership in the target business.
--
-- This is intentionally later than 998_create_all_missing_tables.sql because
-- that migration grants client DML broadly. The 52-z prefix sorts after the
-- repository's existing 51-z closure migrations on this release candidate.

BEGIN;

-- Remove every permissive INSERT/ALL policy on leads, not just the two names
-- currently present in the migration history. This prevents an older or
-- out-of-band permissive policy from surviving beside the new staff policy.
DO $policies$
DECLARE
  v_policy record;
BEGIN
  FOR v_policy IN
    SELECT polname
    FROM pg_catalog.pg_policy
    WHERE polrelid = 'public.leads'::regclass
      AND polcmd IN ('a', '*')
  LOOP
    EXECUTE pg_catalog.format('DROP POLICY %I ON public.leads', v_policy.polname);
  END LOOP;
END
$policies$;

ALTER TABLE public.leads ENABLE ROW LEVEL SECURITY;

-- Public clients must use submit_public_lead(). Keep authenticated INSERT for
-- staff CSV/manual entry; the RLS policy below supplies the tenant boundary.
REVOKE INSERT ON TABLE public.leads FROM anon, PUBLIC;
GRANT INSERT ON TABLE public.leads TO authenticated;

CREATE OR REPLACE FUNCTION public.can_create_lead_for_business(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
  SELECT p_business_id IS NOT NULL
     AND EXISTS (
       SELECT 1
       FROM public.staff AS s
       WHERE s.user_id = auth.uid()
         AND s.business_id = p_business_id
         AND COALESCE(s.is_active, s.active, true) = true
     );
$function$;

REVOKE ALL ON FUNCTION public.can_create_lead_for_business(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_create_lead_for_business(uuid) TO authenticated;

CREATE POLICY leads_staff_insert
  ON public.leads
  FOR INSERT
  TO authenticated
  WITH CHECK (public.can_create_lead_for_business(business_id));

CREATE OR REPLACE FUNCTION public.submit_public_lead(
  p_business_slug text,
  p_full_name text,
  p_email text,
  p_company_name text DEFAULT NULL,
  p_phone text DEFAULT NULL,
  p_message text DEFAULT NULL,
  p_interested_in text DEFAULT NULL,
  p_source text DEFAULT 'website',
  p_referrer text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_slug text := lower(btrim(COALESCE(p_business_slug, '')));
  v_full_name text := btrim(COALESCE(p_full_name, ''));
  v_email text := lower(btrim(COALESCE(p_email, '')));
  v_source text := COALESCE(NULLIF(btrim(p_source), ''), 'website');
BEGIN
  -- Public intake is intentionally anonymous. Signed-in users must use the
  -- authenticated CRM workflow, which is protected by the staff RLS policy.
  IF auth.uid() IS NOT NULL THEN
    RAISE EXCEPTION 'anonymous endpoint only' USING ERRCODE = '42501';
  END IF;

  IF length(v_slug) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid submission' USING ERRCODE = '22023';
  END IF;

  SELECT b.id
    INTO v_business_id
    FROM public.businesses AS b
   WHERE b.slug = v_slug;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'unknown form' USING ERRCODE = 'P0002';
  END IF;

  IF length(v_full_name) NOT BETWEEN 1 AND 200
     OR length(v_email) > 254
     OR v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
     OR length(COALESCE(p_company_name, '')) > 200
     OR length(COALESCE(p_phone, '')) > 50
     OR length(COALESCE(p_message, '')) > 5000
     OR length(COALESCE(p_interested_in, '')) > 100
     OR length(v_source) > 100
     OR length(COALESCE(p_referrer, '')) > 2000
  THEN
    RAISE EXCEPTION 'invalid submission' USING ERRCODE = '22023';
  END IF;

  -- Serialize submissions per business so concurrent requests cannot race
  -- past the per-email and business-wide safety limits.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('public_lead:' || v_business_id::text, 0)
  );

  IF (
    SELECT count(*)
      FROM public.leads AS l
     WHERE l.business_id = v_business_id
       AND lower(l.email) = v_email
       AND l.metadata->>'intake_method' = 'public_form'
       AND l.created_at > now() - interval '1 hour'
  ) >= 3
  OR (
    SELECT count(*)
      FROM public.leads AS l
     WHERE l.business_id = v_business_id
       AND l.metadata->>'intake_method' = 'public_form'
       AND l.created_at > now() - interval '1 hour'
  ) >= 100
  THEN
    RAISE EXCEPTION 'too many submissions' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.leads (
    business_id,
    full_name,
    company_name,
    email,
    phone,
    message,
    interested_in,
    source,
    referrer,
    metadata
  )
  VALUES (
    v_business_id,
    v_full_name,
    NULLIF(btrim(COALESCE(p_company_name, '')), ''),
    v_email,
    NULLIF(btrim(COALESCE(p_phone, '')), ''),
    NULLIF(btrim(COALESCE(p_message, '')), ''),
    NULLIF(btrim(COALESCE(p_interested_in, '')), ''),
    v_source,
    NULLIF(btrim(COALESCE(p_referrer, '')), ''),
    pg_catalog.jsonb_build_object('intake_method', 'public_form')
  );
END;
$function$;

-- Do not leave the default PUBLIC EXECUTE grant on a SECURITY DEFINER RPC.
REVOKE ALL ON FUNCTION public.submit_public_lead(text,text,text,text,text,text,text,text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_public_lead(text,text,text,text,text,text,text,text,text)
  TO anon;

COMMIT;
