-- Public booking boundary hardening.
-- Anonymous clients use narrow SECURITY DEFINER RPCs; they do not access
-- tenant booking tables directly. The booking writer validates the business,
-- service and optional staff member before writing any customer or appointment data.

DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

CREATE OR REPLACE FUNCTION public.get_public_booking_data_by_slug(p_business_slug TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_slug TEXT;
  v_business_name TEXT;
  v_services JSONB;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RETURN NULL;
  END IF;

  -- businesses.name is the canonical production column (not business_name).
  SELECT b.id, b.slug, b.name
    INTO v_business_id, v_slug, v_business_name
  FROM public.businesses b
  WHERE b.slug = p_business_slug
    AND b.slug IS NOT NULL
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
      ) ORDER BY s.name
    ),
    '[]'::jsonb
  )
  INTO v_services
  FROM public.services s
  WHERE s.business_id = v_business_id
    AND s.is_active IS TRUE;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'slug', v_slug,
      'business_name', v_business_name
    ),
    'services', v_services
  );
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_data_by_slug(TEXT)
  IS 'Returns only public business display fields and active service catalogue for a booking page; replaces anonymous direct table reads.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug TEXT,
  p_service_id UUID,
  p_start_time TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (
  start_time TIMESTAMPTZ,
  end_time TIMESTAMPTZ,
  status TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = ''
     OR p_start_time IS NULL OR p_end_time IS NULL
     OR p_end_time <= p_start_time
     OR p_end_time > p_start_time + INTERVAL '1 day' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug
    AND b.slug IS NOT NULL;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id
      AND s.business_id = v_business_id
      AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, true) IS TRUE
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.status
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_end_time
    AND a.end_time > p_start_time
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id);
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  IS 'Returns only occupied booking windows for one active service and one bounded day window; does not expose appointment or customer details.';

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
RETURNS TABLE(booking_reference TEXT, appointment_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = ''
     OR p_name IS NULL OR btrim(p_name) = ''
     OR p_email IS NULL OR btrim(p_email) = ''
     OR p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'business, name, email and a future appointment time are required'
      USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug
    AND b.slug IS NOT NULL;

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
    SELECT 1 FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, true) IS TRUE
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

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

COMMENT ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID)
  IS 'Creates a public booking only for a valid business slug, active service and optional active staff member in that same business.';

REVOKE ALL ON FUNCTION public.get_public_booking_data_by_slug(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;

-- Remove every direct anonymous table privilege; the SECURITY DEFINER RPCs
-- above are the only public booking surface. Authenticated staff RLS remains.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.businesses FROM anon';
    EXECUTE 'REVOKE ALL ON TABLE public.appointments FROM anon';
    EXECUTE 'REVOKE ALL ON TABLE public.clients FROM anon';
    EXECUTE 'REVOKE ALL ON TABLE public.services FROM anon';
    EXECUTE 'REVOKE ALL ON TABLE public.staff FROM anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO authenticated';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
