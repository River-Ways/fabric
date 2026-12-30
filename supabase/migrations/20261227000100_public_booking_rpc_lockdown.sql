-- Public booking API boundary: expose only the catalog and availability data
-- required by the public booking page. All writes remain in the atomic booking RPC.

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_services jsonb;
BEGIN
  -- No tenant is inferred for the generic /book route. A public booking
  -- link must identify the business explicitly by its published slug.
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RETURN jsonb_build_object('business', NULL, 'services', '[]'::jsonb);
  END IF;

  SELECT b.* INTO v_business
  FROM public.businesses AS b
  WHERE b.slug = p_business_slug
  LIMIT 1;

  IF v_business.id IS NULL THEN
    RETURN jsonb_build_object('business', NULL, 'services', '[]'::jsonb);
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
      ) ORDER BY s.name
    ),
    '[]'::jsonb
  )
  INTO v_services
  FROM public.services AS s
  WHERE s.business_id = v_business.id
    AND s.is_active IS TRUE;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business.id,
      'slug', v_business.slug,
      'business_name', v_business.name
    ),
    'services', v_services
  );
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text) IS
  'Public booking catalog. Returns only a business public identifier/name and active service catalog fields.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_service_id uuid,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_day_start IS NULL OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end - p_day_start > interval '26 hours' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses AS b
  WHERE b.slug = p_business_slug
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.services AS s
    WHERE s.id = p_service_id
      AND s.business_id = v_business_id
      AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff AS st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments AS a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (
      p_staff_id IS NULL
      OR a.staff_id IS NULL
      OR a.staff_id = p_staff_id
    );
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) IS
  'Public booking availability. Returns only occupied time intervals for a validated public business and active service.';

-- SECURITY DEFINER functions are intentional, narrowly scoped public endpoints.
-- Remove inherited PUBLIC/default EXECUTE and grant only the API roles required.
REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) TO anon, authenticated;
-- Re-declare the writer so tenant validation is enforced inside the
-- SECURITY DEFINER boundary, not trusted to caller-supplied IDs.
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
SET search_path = ''
AS $$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = ''
     OR p_email IS NULL OR btrim(p_email) = ''
     OR p_start_time IS NULL THEN
    RAISE EXCEPTION 'name, email and start time are required' USING ERRCODE = '22023';
  END IF;

  IF p_start_time <= now() THEN
    RAISE EXCEPTION 'appointment start time must be in the future' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- Serialize same-tenant bookings before checking overlap to prevent races.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

  IF EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end
      AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  -- A public booking must never overwrite an existing customer's profile
  -- merely because a caller supplied their email address.
  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), p_phone)
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients AS c
    WHERE c.business_id = v_business_id
      AND c.email = lower(btrim(p_email));
  END IF;

  v_ref := 'APT-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  INSERT INTO public.appointments (
    business_id, client_id, service_id, staff_id,
    start_time, end_time, status, notes, booking_reference
  )
  VALUES (
    v_business_id, v_client_id, p_service_id, p_staff_id,
    p_start_time, v_end, 'confirmed', p_notes, v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$$;

-- The existing atomic booking writer is also a public SECURITY DEFINER endpoint;
-- restrict its EXECUTE grant to the API roles and pin its search path.
ALTER FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)
  SET search_path = '';
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;

-- Close legacy anonymous table access. Authenticated tenant policies remain intact.
-- Remove every direct table privilege from anonymous bookers, including any
-- residual INSERT/UPDATE/DELETE grants not covered by the legacy policies.
REVOKE ALL ON TABLE public.appointments, public.businesses, public.clients, public.services, public.staff FROM anon;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

-- Close two unrelated anonymous privilege leaks found by the live grant inventory.
-- user_xp is user-owned gamification state; the application uses it only after
-- authentication and the existing authenticated owner policy remains in place.
REVOKE ALL ON TABLE public.user_xp FROM anon;
DROP POLICY IF EXISTS "user_xp_own" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_delete" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_insert" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_select" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_update" ON public.user_xp;
CREATE POLICY "user_xp_own"
  ON public.user_xp
  FOR ALL
  TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

-- The legacy blanket table grant also left non-DML privileges on several
-- permissive, authenticated business tables. RLS does not govern TRUNCATE,
-- and REFERENCES/TRIGGER/MAINTAIN are not required by the browser CRUD paths.
-- Keep existing SELECT/INSERT/UPDATE/DELETE behavior and remove only these
-- unnecessary structural/maintenance privileges.
DO $privilege_guard$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['business_branding','businesses','staff','user_xp'] LOOP
    IF to_regclass(format('public.%I', v_table)) IS NOT NULL THEN
      EXECUTE format(
        'REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.%I FROM authenticated',
        v_table
      );
      -- MAINTAIN was introduced in PostgreSQL 17. Keep this migration
      -- compatible with the PostgreSQL 15 CI service while closing it on the
      -- PostgreSQL 17 production project.
      IF current_setting('server_version_num')::integer >= 170000 THEN
        EXECUTE format('REVOKE MAINTAIN ON TABLE public.%I FROM authenticated', v_table);
      END IF;
    END IF;
  END LOOP;
END $privilege_guard$;

-- Currency conversion is used by authenticated application flows, not public
-- visitors. Remove inherited PUBLIC EXECUTE from these SECURITY DEFINER helpers.
ALTER FUNCTION public.convert_currency(numeric, text, text) SET search_path = '';
ALTER FUNCTION public.get_exchange_rate(text, text) SET search_path = '';
REVOKE ALL ON FUNCTION public.convert_currency(numeric, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_exchange_rate(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.convert_currency(numeric, text, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_exchange_rate(text, text) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
