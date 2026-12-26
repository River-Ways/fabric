-- Public booking confidentiality boundary.
-- Anonymous customers may check candidate slot availability, but must never
-- enumerate appointment rows, booking references, client IDs, or notes.

-- Remove anonymous table access completely. Public booking is exposed only
-- through the two narrowly scoped RPCs below.
REVOKE ALL PRIVILEGES ON TABLE public.appointments FROM anon;
REVOKE ALL PRIVILEGES ON TABLE public.appointments FROM PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.businesses FROM anon;
REVOKE ALL PRIVILEGES ON TABLE public.businesses FROM PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.clients FROM anon;
REVOKE ALL PRIVILEGES ON TABLE public.clients FROM PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.services FROM anon;
REVOKE ALL PRIVILEGES ON TABLE public.services FROM PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.staff FROM anon;
REVOKE ALL PRIVILEGES ON TABLE public.staff FROM PUBLIC;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.appointments FROM PUBLIC;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM PUBLIC;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM PUBLIC;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.services FROM PUBLIC;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE SELECT ON TABLE public.staff FROM PUBLIC;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM PUBLIC;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM PUBLIC;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.clients FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.get_public_booking_catalog(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_result jsonb;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT jsonb_build_object(
    'business', jsonb_build_object('id', b.id, 'slug', b.slug, 'business_name', b.name),
    'services', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', s.name, 'description', s.description,
        'duration_minutes', s.duration_minutes, 'price', s.price, 'color', s.color
      ) ORDER BY s.name)
      FROM public.services s
      WHERE s.business_id = b.id AND s.is_active = true
    ), '[]'::jsonb)
  ) INTO v_result
  FROM public.businesses b
  WHERE b.id = v_business_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_booking_catalog(text) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_catalog(text) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_catalog(text) TO authenticated';
  END IF;
END $$;

DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
REVOKE SELECT ON public.appointments FROM anon, PUBLIC;

CREATE OR REPLACE FUNCTION public.get_public_booking_slot_availability(
  p_business_slug text,
  p_service_id uuid,
  p_staff_id uuid,
  p_slot_starts timestamptz[]
)
RETURNS TABLE (slot_start timestamptz, available boolean)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = ''
     OR p_service_id IS NULL
     OR p_slot_starts IS NULL
     OR cardinality(p_slot_starts) = 0
     OR cardinality(p_slot_starts) > 50 THEN
    RAISE EXCEPTION 'invalid availability request' USING ERRCODE = '22023';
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
    AND s.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND st.active = true
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT requested.slot_start,
         NOT EXISTS (
           SELECT 1
           FROM public.appointments a
           WHERE a.business_id = v_business_id
             AND a.status IN ('confirmed', 'pending')
             AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
             AND a.start_time < requested.slot_start + make_interval(mins => v_duration)
             AND a.end_time > requested.slot_start
         ) AS available
  FROM unnest(p_slot_starts) WITH ORDINALITY AS requested(slot_start, ordinal)
  ORDER BY requested.ordinal;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_slot_availability(text, uuid, uuid, timestamptz[])
  IS 'Public booking availability only. Returns caller-supplied candidate timestamps and booleans; never exposes appointment rows or customer data.';

REVOKE ALL ON FUNCTION public.get_public_booking_slot_availability(text, uuid, uuid, timestamptz[]) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_slot_availability(text, uuid, uuid, timestamptz[]) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_slot_availability(text, uuid, uuid, timestamptz[]) TO authenticated';
  END IF;
END $$;


-- Keep the booking write RPC aligned with the read boundary: validate staff
-- membership and serialize competing requests before checking for overlap.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_name text,
  p_email text,
  p_start_time timestamptz,
  p_phone text DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (booking_reference text, appointment_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
  v_client_id uuid;
  v_end timestamptz;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = ''
     OR p_email IS NULL OR btrim(p_email) = ''
     OR p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'valid name, email and future start time are required'
      USING ERRCODE = '22023';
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
    AND s.is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND st.active = true
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));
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

  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), p_phone)
  ON CONFLICT (business_id, email)
  DO UPDATE SET business_name = EXCLUDED.business_name,
                phone = COALESCE(EXCLUDED.phone, public.clients.phone)
  RETURNING id INTO v_client_id;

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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO authenticated';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
