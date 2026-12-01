-- Close direct anonymous table access for public booking.
--
-- Public booking now exposes only a deliberately small projection through
-- SECURITY DEFINER RPCs. Anonymous callers never receive tenant rows or
-- customer records directly from businesses/services/staff/appointments.
-- Booking writes remain scoped to book_appointment_by_slug().
BEGIN;

DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

REVOKE ALL ON TABLE public.clients FROM PUBLIC, anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;

REVOKE ALL ON TABLE public.appointments FROM PUBLIC, anon;
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;

REVOKE ALL ON TABLE public.businesses FROM PUBLIC, anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE ALL ON TABLE public.services FROM PUBLIC, anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE ALL ON TABLE public.staff FROM PUBLIC, anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text DEFAULT NULL)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  WITH target_business AS (
    SELECT b.id, b.slug, b.business_name, b.created_at
    FROM public.businesses b
    WHERE (p_business_slug IS NOT NULL AND b.slug = p_business_slug)
       OR (p_business_slug IS NULL AND b.slug IS NOT NULL)
    ORDER BY b.created_at ASC, b.id
    LIMIT 1
  )
  SELECT jsonb_build_object(
    'business', jsonb_build_object(
      'id', b.id,
      'slug', b.slug,
      'business_name', b.business_name
    ),
    'services', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'description', s.description,
        'duration_minutes', s.duration_minutes,
        'price', s.price,
        'color', s.color
      ) ORDER BY s.name)
      FROM public.services s
      WHERE s.business_id = b.id
        AND s.is_active IS TRUE
    ), '[]'::jsonb)
  )
  FROM target_business b;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text)
  IS 'Public booking read model. Exposes only the selected business identity and active service catalogue; no direct tenant table access is granted to anon.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (
  start_time timestamptz,
  end_time timestamptz,
  staff_id uuid,
  status text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_business_slug IS NULL OR p_day_start IS NULL OR p_day_end IS NULL OR p_day_end <= p_day_start THEN
    RAISE EXCEPTION 'valid business slug and time window are required' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug;

  IF v_business_id IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id, a.status::text
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (p_staff_id IS NULL OR a.staff_id = p_staff_id)
  ORDER BY a.start_time;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid)
  IS 'Returns only occupied time windows for a public booking page. Never returns client identity, notes, or booking references.';

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
