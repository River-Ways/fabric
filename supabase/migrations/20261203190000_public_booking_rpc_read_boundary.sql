-- Close the legacy anonymous table-access path for public appointments.
-- Public booking now uses narrow SECURITY DEFINER RPCs for catalog reads,
-- availability reads, and the existing atomic booking write RPC.
\set ON_ERROR_STOP on

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
  SELECT jsonb_build_object(
    'business', jsonb_build_object('business_name', b.business_name, 'slug', b.slug),
    'services', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', s.name, 'description', s.description,
        'duration_minutes', s.duration_minutes, 'price', s.price, 'color', s.color
      ) ORDER BY s.name)
      FROM public.services s
      WHERE s.business_id = b.id AND s.is_active IS TRUE
    ), '[]'::jsonb)
  )
  FROM public.businesses b
  WHERE b.slug = p_business_slug
  LIMIT 1;
$function$;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text, p_service_id uuid, p_day_start timestamptz,
  p_day_end timestamptz, p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz, staff_id uuid, status text)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE v_business_id uuid;
BEGIN
  IF p_day_start IS NULL OR p_day_end IS NULL OR p_day_end <= p_day_start THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;
  SELECT b.id INTO v_business_id FROM public.businesses b WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id AND s.business_id = v_business_id AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'booking page or service not found' USING ERRCODE = '22023';
  END IF;
  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id, a.status
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.start_time < p_day_end AND a.end_time > p_day_start
    AND a.status IN ('confirmed', 'pending')
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) TO anon, authenticated;

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

NOTIFY pgrst, 'reload schema';
