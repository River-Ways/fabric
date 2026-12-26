-- Final public-surface closure for business booking.
--
-- Public booking previously mixed SECURITY DEFINER writes with direct anon
-- reads/writes against tenant tables. This migration makes the entire public
-- journey RPC-scoped, removes anonymous table privileges, and retires legacy
-- permissive policies. The booking RPCs return only the public projection.
--
-- This file sorts after all existing z-prefixed closures so no later migration
-- can silently re-grant the anonymous table privileges removed here.

BEGIN;

-- Retire the direct anonymous booking policies. Public booking now uses the
-- SECURITY DEFINER RPCs below; clients and appointments are never table APIs.
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

-- Migration 041 installed global permissive policies. The staff policy is
-- already replaced by the tenant-scoped policies in 20260912223927; businesses
-- and user_xp need the same explicit closure here.
DROP POLICY IF EXISTS "Allow all on businesses" ON public.businesses;
DROP POLICY IF EXISTS "Allow all on user_xp" ON public.user_xp;

ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS businesses_member_select ON public.businesses;
CREATE POLICY businesses_member_select
  ON public.businesses FOR SELECT TO authenticated
  USING (
    id IN (
      SELECT accessible.business_id
      FROM public.get_current_accessible_businesses() accessible
    )
  );

-- Active service rows are public only through get_public_booking_page().
-- Direct authenticated reads remain limited to the caller's accessible businesses.
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "services_business_select" ON public.services;
CREATE POLICY services_business_select
  ON public.services FOR SELECT TO authenticated
  USING (
    business_id IN (
      SELECT accessible.business_id
      FROM public.get_current_accessible_businesses() accessible
    )
  );

DROP POLICY IF EXISTS businesses_owner_admin_update ON public.businesses;
CREATE POLICY businesses_owner_admin_update
  ON public.businesses FOR UPDATE TO authenticated
  USING (
    id IN (
      SELECT accessible.business_id
      FROM public.get_current_accessible_businesses() accessible
      WHERE accessible.access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  )
  WITH CHECK (
    id IN (
      SELECT accessible.business_id
      FROM public.get_current_accessible_businesses() accessible
      WHERE accessible.access_role IN ('owner', 'admin', 'group_owner', 'group_admin')
    )
  );

-- Remove table-level grants inherited by anon/PUBLIC. Authenticated member
-- access remains governed by the existing tenant policies and column grants.
REVOKE SELECT ON TABLE public.appointments FROM PUBLIC;
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM PUBLIC;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM PUBLIC;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM PUBLIC;
REVOKE DELETE ON TABLE public.appointments FROM anon;

REVOKE SELECT ON TABLE public.businesses FROM PUBLIC;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM PUBLIC;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM PUBLIC;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM PUBLIC;
REVOKE DELETE ON TABLE public.businesses FROM anon;

REVOKE SELECT ON TABLE public.clients FROM PUBLIC;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM PUBLIC;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM PUBLIC;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM PUBLIC;
REVOKE DELETE ON TABLE public.clients FROM anon;

REVOKE SELECT ON TABLE public.services FROM PUBLIC;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM PUBLIC;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM PUBLIC;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM PUBLIC;
REVOKE DELETE ON TABLE public.services FROM anon;

REVOKE SELECT ON TABLE public.staff FROM PUBLIC;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM PUBLIC;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM PUBLIC;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM PUBLIC;
REVOKE DELETE ON TABLE public.staff FROM anon;

-- XP is private to the authenticated user. The legacy global policy from 041
-- has been removed above; keep the existing "XP own" policy as the only client
-- row policy and prevent anonymous access entirely.
REVOKE ALL PRIVILEGES ON TABLE public.user_xp FROM PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.user_xp FROM anon;

-- Public booking page projection: only a business's public slug and active
-- service catalogue are returned. No business, staff, client or appointment
-- table is directly readable by anon.
CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_business_slug text;
  v_services jsonb;
BEGIN
  IF p_business_slug IS NULL
     OR length(btrim(p_business_slug)) = 0
     OR length(btrim(p_business_slug)) > 120 THEN
    RETURN NULL;
  END IF;

  SELECT b.id, b.slug
    INTO v_business_id, v_business_slug
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'description', s.description,
        'duration_minutes', s.duration_minutes,
        'price', s.price,
        'color', s.color
      ) ORDER BY s.name, s.id
    ),
    '[]'::jsonb
  )
  INTO v_services
  FROM public.services s
  WHERE s.business_id = v_business_id
    AND s.is_active IS TRUE;

  RETURN jsonb_build_object(
    'business', jsonb_build_object('id', v_business_id, 'slug', v_business_slug),
    'services', v_services
  );
END;
$function$;

COMMENT ON FUNCTION public.get_public_booking_page(text)
  IS 'Public booking read projection. Returns only business id/slug and active public service fields for the supplied slug.';

-- Availability projection: returns busy intervals only, never appointment
-- references, client ids, notes, or other customer data.
CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_service_id uuid,
  p_day_start timestamptz,
  p_day_end timestamptz
)
RETURNS TABLE(start_time timestamptz, end_time timestamptz, status text)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_business_slug IS NULL
     OR length(btrim(p_business_slug)) = 0
     OR length(btrim(p_business_slug)) > 120 THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF p_day_start IS NULL
     OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end > p_day_start + interval '25 hours'
     OR p_day_start < now() - interval '1 day'
     OR p_day_start > now() + interval '91 days' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.services s
    WHERE s.id = p_service_id
      AND s.business_id = v_business_id
      AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.status
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
  ORDER BY a.start_time
  LIMIT 500;
END;
$function$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz)
  IS 'Public booking availability projection. Returns only busy intervals for one active service and one bounded day window.';

-- Harden the existing public write RPC. It never accepts direct table access,
-- does not let a repeat booker overwrite an existing client's profile, and
-- validates the submitted identity and booking window server-side.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(
  p_business_slug TEXT,
  p_service_id UUID,
  p_name TEXT,
  p_email TEXT,
  p_start_time TIMESTAMPTZ,
  p_phone TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (booking_reference TEXT, appointment_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_name IS NULL OR length(btrim(p_name)) = 0 OR length(btrim(p_name)) > 160 THEN
    RAISE EXCEPTION 'name is required and must be at most 160 characters' USING ERRCODE = '22023';
  END IF;

  IF p_email IS NULL
     OR length(btrim(p_email)) > 254
     OR btrim(p_email) !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$' THEN
    RAISE EXCEPTION 'a valid email address is required' USING ERRCODE = '22023';
  END IF;

  IF p_phone IS NOT NULL AND length(btrim(p_phone)) > 40 THEN
    RAISE EXCEPTION 'phone number is too long' USING ERRCODE = '22023';
  END IF;

  IF p_notes IS NOT NULL AND length(p_notes) > 2000 THEN
    RAISE EXCEPTION 'booking notes are too long' USING ERRCODE = '22023';
  END IF;

  IF p_start_time IS NULL
     OR p_start_time < now() + interval '5 minutes'
     OR p_start_time > now() + interval '91 days' THEN
    RAISE EXCEPTION 'booking time must be between five minutes and 91 days from now' USING ERRCODE = '22023';
  END IF;

  IF p_business_slug IS NULL
     OR length(btrim(p_business_slug)) = 0
     OR length(btrim(p_business_slug)) > 120 THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.active, true) IS TRUE
      AND COALESCE(s.is_active, true) IS TRUE
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  IF EXISTS (
    SELECT 1
    FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end
      AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
  ON CONFLICT (business_id, email) DO NOTHING;

  SELECT c.id INTO v_client_id
  FROM public.clients c
  WHERE c.business_id = v_business_id
    AND c.email = lower(btrim(p_email))
  LIMIT 1;

  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'could not attach booking contact' USING ERRCODE = 'P0001';
  END IF;

  v_ref := 'APT-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  INSERT INTO public.appointments (
    business_id, client_id, service_id, staff_id,
    start_time, end_time, status, notes, booking_reference
  )
  VALUES (
    v_business_id, v_client_id, p_service_id, p_staff_id,
    p_start_time, v_end, 'confirmed', NULLIF(btrim(p_notes), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$function$;

-- Functions are executable only by the public booking roles. No default PUBLIC
-- EXECUTE grant is retained on SECURITY DEFINER entrypoints.
REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;

-- Migration-time assertions: fail closed if any anonymous table grant or
-- global business policy survives, or if the intended public RPCs are not
-- executable by anon after direct table access is removed.
DO $verify$
DECLARE
  v_table text;
  v_privilege text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['appointments', 'businesses', 'clients', 'services', 'staff', 'user_xp'] LOOP
    FOREACH v_privilege IN ARRAY ARRAY['SELECT', 'INSERT', 'UPDATE', 'DELETE'] LOOP
      IF has_table_privilege('anon', format('public.%I', v_table), v_privilege) THEN
        RAISE EXCEPTION 'anonymous role retains % on public.%', v_privilege, v_table;
      END IF;
    END LOOP;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'businesses'
      AND policyname = 'Allow all on businesses'
  ) THEN
    RAISE EXCEPTION 'global Allow all on businesses policy remains active';
  END IF;

  IF NOT has_function_privilege('anon', 'public.get_public_booking_page(text)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_booking_availability(text, uuid, timestamptz, timestamptz)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous booking RPC execution grants are incomplete';
  END IF;
END;
$verify$;

NOTIFY pgrst, 'reload schema';

COMMIT;
