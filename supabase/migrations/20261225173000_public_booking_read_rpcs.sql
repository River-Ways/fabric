-- Public booking read surface: expose only fields needed by an anonymous booker.
-- Tenant table reads remain private; the public page uses these scoped RPCs.
\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_services jsonb;
  v_staff jsonb;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) = 0 OR length(p_business_slug) > 160 THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT b.* INTO v_business
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', s.id,
    'name', s.name,
    'description', s.description,
    'duration_minutes', s.duration_minutes,
    'price', s.price,
    'color', s.color
  ) ORDER BY s.name), '[]'::jsonb)
  INTO v_services
  FROM public.services s
  WHERE s.business_id = v_business.id
    AND s.is_active IS TRUE;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', st.id,
    'full_name', st.full_name,
    'avatar_url', st.avatar_url,
    'bio', st.bio
  ) ORDER BY st.full_name), '[]'::jsonb)
  INTO v_staff
  FROM public.staff st
  WHERE st.business_id = v_business.id
    AND COALESCE(st.is_active, st.active, TRUE) = TRUE;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business.id,
      'slug', v_business.slug,
      'business_name', COALESCE(to_jsonb(v_business)->>'business_name', to_jsonb(v_business)->>'name', 'Book an Appointment')
    ),
    'services', v_services,
    'staff', v_staff
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_day date,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE(start_time timestamptz, end_time timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_day_start timestamptz;
  v_day_end timestamptz;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) = 0 OR length(p_business_slug) > 160 OR p_day IS NULL THEN
    RAISE EXCEPTION 'invalid booking availability request' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  v_day_start := p_day::timestamp AT TIME ZONE 'UTC';
  v_day_end := (p_day + 1)::timestamp AT TIME ZONE 'UTC';

  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND (p_staff_id IS NULL OR a.staff_id = p_staff_id OR a.staff_id IS NULL)
    AND a.start_time < v_day_end
    AND a.end_time > v_day_start;
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, date, uuid) FROM PUBLIC;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, date, uuid) TO anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, date, uuid) TO authenticated;
  END IF;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text) IS
  'Public booking projection. Returns one slug-selected business, active service display fields, and public staff display fields only.';
COMMENT ON FUNCTION public.get_public_booking_availability(text, date, uuid) IS
  'Public booking availability projection. Returns occupied time windows only; never exposes client identity, notes, or booking references.';

NOTIFY pgrst, 'reload schema';
