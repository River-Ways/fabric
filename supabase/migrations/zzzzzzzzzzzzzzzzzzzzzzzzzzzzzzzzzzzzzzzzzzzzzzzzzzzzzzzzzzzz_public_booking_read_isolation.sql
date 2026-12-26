-- Public booking read isolation.
--
-- Public booking is an RPC-only surface. Anonymous callers must never query
-- tenant tables directly: the old page read all active services, staff rows,
-- and appointment windows through PostgREST, while legacy RLS policies exposed
-- client and appointment rows beyond the booking flow.
--
-- The read RPCs below return only the public service catalogue and anonymous
-- availability windows. The write RPC remains atomic and validates tenant
-- relationships before inserting.

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

REVOKE ALL PRIVILEGES ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.clients FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.services FROM anon, PUBLIC;
REVOKE ALL PRIVILEGES ON TABLE public.staff FROM anon, PUBLIC;

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_page jsonb;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT jsonb_build_object(
    'id', b.id,
    'business_name', b.name,
    'slug', b.slug,
    'services', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', s.id,
          'name', s.name,
          'description', s.description,
          'duration_minutes', s.duration_minutes,
          'price', s.price,
          'color', s.color
        ) ORDER BY s.name
      )
      FROM public.services s
      WHERE s.business_id = b.id
        AND s.is_active IS TRUE
    ), '[]'::jsonb)
  )
  INTO v_page
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug);

  RETURN v_page;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text)
  IS 'Public booking read contract. Returns only the named business public name/slug and its active service catalogue; never exposes raw business, service, or staff table rows.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_service_id uuid,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) NOT BETWEEN 1 AND 120
     OR p_day_start IS NULL OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end - p_day_start > interval '26 hours' THEN
    RAISE EXCEPTION 'invalid availability request' USING ERRCODE = '22023';
  END IF;

  SELECT b.id
  INTO v_business_id
  FROM public.businesses b
  JOIN public.services s
    ON s.business_id = b.id
   AND s.id = p_service_id
   AND s.is_active IS TRUE
  WHERE b.slug = btrim(p_business_slug);

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking service not found' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'booking provider not found' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (
      p_staff_id IS NULL
      OR a.staff_id = p_staff_id
      OR a.staff_id IS NULL
    )
  ORDER BY a.start_time;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid)
  IS 'Public booking availability contract. Returns only busy start/end windows for the selected business and day; no appointment IDs, client data, notes, or booking references.';

-- Harden the existing public write RPC as well: constrain caller-controlled
-- input, validate provider tenancy, and serialize bookings per business so
-- concurrent requests cannot both pass the overlap check.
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
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_client_id uuid;
  v_duration integer;
  v_end timestamptz;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) NOT BETWEEN 1 AND 120
     OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 120
     OR p_email IS NULL OR length(btrim(p_email)) > 320
     OR btrim(p_email) !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     OR p_start_time IS NULL OR p_start_time <= now()
     OR (p_phone IS NOT NULL AND length(p_phone) > 40)
     OR (p_notes IS NOT NULL AND length(p_notes) > 2000) THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
  END IF;

  SELECT b.id
  INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug);

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes
  INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'booking provider not found' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- A business-level transaction lock prevents overlapping concurrent
  -- bookings from racing through the availability check.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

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
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), p_phone)
  ON CONFLICT (business_id, email)
  DO UPDATE SET
    business_name = EXCLUDED.business_name,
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

COMMENT ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)
  IS 'Public booking write contract. Validates the business/service/provider relationship, bounds caller input, serializes booking attempts per business, prevents overlapping appointments, and returns only the booking reference and appointment ID.';

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
