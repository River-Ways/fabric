-- zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql
--
-- Closes the anonymous read/write surface on the tenant booking tables that the
-- public booking page reaches directly, and moves that read path behind
-- SECURITY DEFINER RPCs.
--
-- CONFIRMED EXPOSURE (reproduced on a fresh postgres:15 replay)
--   clients_public_update  (roles {anon,authenticated})  USING (business_id IS NOT NULL)
--   clients_public_insert  (roles {public})              WITH CHECK (business_id IS NOT NULL)
--   appointments_public_select_by_ref (roles {public})   USING (booking_reference IS NOT NULL)
--   appointments_public_insert        (roles {public})   WITH CHECK (service belongs to business)
--   anon also holds table SELECT on appointments/services and arwd on businesses.
--
-- Effect: an unauthenticated caller can UPDATE *any* tenant's client rows
-- (business_id IS NOT NULL is satisfied by every row) and read *every*
-- appointment in the system (booking_reference IS NOT NULL is satisfied by
-- every real booking). This is a cross-tenant confidentiality and integrity
-- defect, not merely a broad grant.
--
-- WHY THE PUBLIC FLOW STILL WORKS
-- The write path already goes through book_appointment_by_slug() (20260822000000),
-- a SECURITY DEFINER RPC that validates the business slug and active service.
-- The read path did not: PublicAppointments.tsx queried businesses, services,
-- staff and appointments directly. This migration adds one SECURITY DEFINER RPC
-- for that read (booking_page_data) and rewrites the page to use it, so the anon
-- role needs no table privileges at all.
--
-- WHY THIS SORTS LAST
-- 998_create_all_missing_tables.sql re-grants table verbs to authenticated and
-- EXECUTE to anon on a lexical-last filename ('9' sorts after '2' and every
-- 'z'). Any revoke in a dated file is undone there. This file uses one more
-- leading 'z' than the previous longest prefix so nothing re-grants after it.
--
-- Idempotent: CREATE OR REPLACE + DROP POLICY IF EXISTS + REVOKE (naturally
-- idempotent). The grant guard tolerates a bare-postgres chain without the
-- anon/authenticated roles.

-- ---------------------------------------------------------------------------
-- 1. Public booking read RPC. Returns ONLY the fields the booking page renders
--    and a minimal availability projection (no client identity, no notes, no
--    other tenant data). A slug is REQUIRED: with no slug it fails closed
--    (business = null) rather than returning an arbitrary default tenant, so a
--    caller cannot enumerate tenants by omitting the slug.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.booking_page_data(p_slug text)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH biz AS (
    SELECT id, name, brand_name, logo_url, slug, industry, address, phone
    FROM public.businesses
    WHERE p_slug IS NOT NULL AND btrim(p_slug) <> '' AND slug = p_slug
    LIMIT 1
  )
  SELECT jsonb_build_object(
    'business', (SELECT to_jsonb(b) FROM biz b),
    'services', COALESCE((
      SELECT jsonb_agg(to_jsonb(s) ORDER BY s.name)
      FROM (
        SELECT id, name, description, duration_minutes, price, color
        FROM public.services
        WHERE business_id = (SELECT id FROM biz) AND COALESCE(is_active, true)
      ) s
    ), '[]'::jsonb),
    'staff', COALESCE((
      SELECT jsonb_agg(to_jsonb(st) ORDER BY st.full_name)
      FROM (
        SELECT id, COALESCE(full_name, name) AS full_name, avatar_url, bio
        FROM public.staff
        WHERE business_id = (SELECT id FROM biz) AND COALESCE(active, is_active, true)
      ) st
    ), '[]'::jsonb),
    'appointments', COALESCE((
      SELECT jsonb_agg(to_jsonb(a))
      FROM (
        SELECT start_time, end_time, staff_id, status
        FROM public.appointments
        WHERE business_id = (SELECT id FROM biz)
          AND status IN ('confirmed', 'pending')
          AND start_time >= date_trunc('day', now())
          AND start_time <  date_trunc('day', now()) + interval '90 days'
      ) a
    ), '[]'::jsonb)
  );
$$;

COMMENT ON FUNCTION public.booking_page_data(text) IS
  'Public booking read path. SECURITY DEFINER so anonymous bookers need no table privileges; returns only business branding, active services, bookable staff and a minimal availability projection for the business identified by slug.';

DO $$
BEGIN
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.booking_page_data(text) TO anon';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.booking_page_data(text) TO authenticated';
EXCEPTION WHEN undefined_object THEN
  RAISE NOTICE 'skipped booking_page_data grants (anon/authenticated roles absent)';
END $$;

-- ---------------------------------------------------------------------------
-- 2. Drop the anonymous policies. The RPC owns the public write path now.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

-- ---------------------------------------------------------------------------
-- 3. Revoke the residual anonymous privileges. The public booking flow reaches
--    these tables only through book_appointment_by_slug() / booking_page_data(),
--    both SECURITY DEFINER (owner context), so no client grant is required.
--    Statements are literal (not dynamic SQL) so the posture is auditable at
--    the text level and a text-based gate can verify it.
-- ---------------------------------------------------------------------------
REVOKE ALL ON TABLE public.clients      FROM anon;
REVOKE ALL ON TABLE public.appointments FROM anon;
REVOKE ALL ON TABLE public.businesses   FROM anon;
REVOKE ALL ON TABLE public.services     FROM anon;
REVOKE ALL ON TABLE public.staff        FROM anon;

-- ---------------------------------------------------------------------------
-- 4. Assert the closure held.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regclass('public.clients') IS NOT NULL AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'clients'
      AND policyname IN ('clients_public_update', 'clients_public_insert')
  ) THEN
    RAISE EXCEPTION 'public booking lockdown failed: anonymous clients policies still present';
  END IF;
  IF to_regclass('public.appointments') IS NOT NULL AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'appointments'
      AND policyname IN ('appointments_public_select_by_ref', 'appointments_public_insert')
  ) THEN
    RAISE EXCEPTION 'public booking lockdown failed: anonymous appointments policies still present';
  END IF;
END $$;
