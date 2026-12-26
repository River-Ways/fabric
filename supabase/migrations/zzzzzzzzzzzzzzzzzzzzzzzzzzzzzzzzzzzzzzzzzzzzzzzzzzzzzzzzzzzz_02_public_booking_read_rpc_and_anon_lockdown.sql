-- Public booking reads now go through narrowly scoped SECURITY DEFINER RPCs.
-- Direct anonymous access to tenant booking tables (businesses, services, staff,
-- clients, appointments) is no longer needed and is closed here.

CREATE OR REPLACE FUNCTION public.get_public_booking_context(p_business_slug TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_business public.businesses%ROWTYPE;
  v_services JSONB;
  v_staff JSONB;
BEGIN
  IF p_business_slug IS NOT NULL AND btrim(p_business_slug) <> '' THEN
    SELECT * INTO v_business FROM public.businesses WHERE slug = p_business_slug LIMIT 1;
  ELSE
    SELECT * INTO v_business FROM public.businesses LIMIT 1;
  END IF;

  IF v_business.id IS NULL THEN
    RETURN jsonb_build_object('business', NULL, 'services', '[]'::jsonb, 'staff', '[]'::jsonb);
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
    AND COALESCE(s.is_active, TRUE);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', st.id,
    'full_name', st.full_name,
    'avatar_url', st.avatar_url,
    'bio', st.bio
  ) ORDER BY st.full_name), '[]'::jsonb)
  INTO v_staff
  FROM public.staff st
  WHERE st.business_id = v_business.id;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business.id,
      'name', v_business.name,
      'business_name', v_business.name,
      'slug', v_business.slug
    ),
    'services', v_services,
    'staff', v_staff
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_booking_slots(
  p_business_slug TEXT,
  p_start_time TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (start_time TIMESTAMPTZ, end_time TIMESTAMPTZ, staff_id UUID, status TEXT)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT a.start_time, a.end_time, a.staff_id, a.status
  FROM public.appointments a
  JOIN public.businesses b ON b.id = a.business_id
  WHERE b.slug = p_business_slug
    AND a.start_time >= p_start_time
    AND a.start_time <= p_end_time
    AND a.status IN ('confirmed', 'pending')
    AND (p_staff_id IS NULL OR a.staff_id = p_staff_id)
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_context(TEXT) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_slots(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_context(TEXT) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_slots(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated';
  END IF;
END $$;

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM anon;

NOTIFY pgrst, 'reload schema';
