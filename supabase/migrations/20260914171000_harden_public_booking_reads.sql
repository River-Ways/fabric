-- Public booking must not expose tenant tables through anonymous PostgREST.
-- The previous appointments SELECT policy allowed any caller to read every
-- appointment with a non-null booking_reference, including client_id,
-- booking_reference, notes and other tenant-owned fields.
--
-- Keep the public booking surface narrow: callers receive only the business
-- presentation fields, public service/staff fields, and availability windows
-- required by the booking page.

CREATE OR REPLACE FUNCTION public.get_public_booking_context(p_business_slug TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_business_id UUID;
  v_business_name TEXT;
  v_slug TEXT;
  v_services JSONB;
  v_staff JSONB;
BEGIN
  SELECT b.id, b.name, b.slug
    INTO v_business_id, v_business_name, v_slug
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', s.id,
      'name', s.name,
      'description', s.description,
      'duration_minutes', s.duration_minutes,
      'price', s.price,
      'color', s.color
    ) ORDER BY s.name
  ), '[]'::jsonb)
  INTO v_services
  FROM public.services s
  WHERE s.business_id = v_business_id
    AND s.is_active = TRUE;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', st.id,
      'full_name', st.full_name,
      'avatar_url', st.avatar_url,
      'bio', st.bio
    ) ORDER BY st.full_name
  ), '[]'::jsonb)
  INTO v_staff
  FROM public.staff st
  WHERE st.business_id = v_business_id;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business_id,
      'business_name', v_business_name,
      'slug', v_slug
    ),
    'services', v_services,
    'staff', v_staff
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug TEXT,
  p_start_time TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (
  start_time TIMESTAMPTZ,
  end_time TIMESTAMPTZ,
  staff_id UUID,
  status TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_business_id UUID;
BEGIN
  IF p_end_time <= p_start_time THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id, a.status::TEXT
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_end_time
    AND a.end_time > p_start_time
    AND (p_staff_id IS NULL OR a.staff_id = p_staff_id OR a.staff_id IS NULL)
  ORDER BY a.start_time;
END;
$$;

DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

REVOKE SELECT ON TABLE public.appointments FROM anon;

GRANT EXECUTE ON FUNCTION public.get_public_booking_context(TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
