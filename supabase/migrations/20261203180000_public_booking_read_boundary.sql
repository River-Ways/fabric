-- Public booking read/write boundary hardening.
-- Anonymous clients use narrow RPCs; they no longer SELECT or mutate tenant
-- booking tables directly. Existing authenticated staff RLS access is intact.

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

  SELECT b.id, b.slug, b.business_name
    INTO v_business_id, v_slug, v_business_name
  FROM public.businesses b
  WHERE (p_business_slug IS NULL OR b.slug = p_business_slug)
    AND b.slug IS NOT NULL
  ORDER BY b.id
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
  IF p_start_time IS NULL OR p_end_time IS NULL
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

-- Remove anonymous table privileges explicitly; authenticated staff grants
-- and tenant RLS policies are deliberately untouched. Dynamic statements keep
-- this migration compatible with bare PostgreSQL installs without Supabase roles.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE SELECT ON TABLE public.appointments FROM anon';
    EXECUTE 'REVOKE INSERT ON TABLE public.appointments FROM anon';
    EXECUTE 'REVOKE SELECT ON TABLE public.businesses FROM anon';
    EXECUTE 'REVOKE INSERT ON TABLE public.clients FROM anon';
    EXECUTE 'REVOKE UPDATE ON TABLE public.clients FROM anon';
    EXECUTE 'REVOKE SELECT ON TABLE public.services FROM anon';
    EXECUTE 'REVOKE SELECT ON TABLE public.staff FROM anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_data_by_slug(TEXT) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) TO authenticated';
  END IF;
END $$;

REVOKE ALL ON FUNCTION public.get_public_booking_data_by_slug(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(TEXT, UUID, TIMESTAMPTZ, TIMESTAMPTZ, UUID) FROM PUBLIC;

-- Keep temporary schemas behind the trusted application schema for the
-- existing SECURITY DEFINER booking write function as well.
ALTER FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID)
  SET search_path = public, pg_temp;

NOTIFY pgrst, 'reload schema';
