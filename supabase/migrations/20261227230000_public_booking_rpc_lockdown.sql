-- Public booking: replace broad anonymous table access with scoped RPCs.
-- Exposes only a business's public catalog and appointment time windows.

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT jsonb_build_object(
    'business', jsonb_build_object('id', b.id, 'slug', b.slug, 'business_name', b.name),
    'services', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', s.name, 'description', s.description,
        'duration_minutes', s.duration_minutes, 'price', s.price, 'color', s.color
      ) ORDER BY s.name)
      FROM public.services s
      WHERE s.business_id = b.id AND s.is_active = TRUE
    ), '[]'::jsonb)
  )
  FROM public.businesses b
  WHERE (
    (p_business_slug IS NOT NULL AND b.slug = p_business_slug)
    OR (p_business_slug IS NULL AND b.slug IS NOT NULL)
  )
  ORDER BY b.created_at ASC NULLS LAST, b.id ASC
  LIMIT 1;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(TEXT)
  IS 'Returns only public booking identity and active services for one business.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug TEXT,
  p_service_id UUID,
  p_day_start TIMESTAMPTZ,
  p_day_end TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (start_time TIMESTAMPTZ, end_time TIMESTAMPTZ, staff_id UUID)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
BEGIN
  IF p_day_start IS NULL OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end - p_day_start > INTERVAL '27 hours' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id AND s.business_id = v_business_id AND s.is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (p_staff_id IS NULL OR a.staff_id = p_staff_id)
  ORDER BY a.start_time;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  IS 'Returns only booked time intervals for a validated public business/service and bounded date window.';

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

  SELECT b.id INTO v_business_id
  FROM public.businesses b WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id AND s.business_id = v_business_id AND s.is_active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- Serialize bookings per tenant before checking for overlapping appointments.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

  IF EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end AND a.end_time > p_start_time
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

REVOKE ALL ON FUNCTION public.get_public_booking_page(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
