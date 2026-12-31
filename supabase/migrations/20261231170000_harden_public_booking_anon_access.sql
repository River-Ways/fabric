-- Close direct anonymous access to tenant booking records.
-- Public booking now uses narrowly scoped SECURITY DEFINER read RPCs; the
-- existing booking write RPC remains the only anonymous write entry point.

DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT jsonb_build_object(
    'business', jsonb_build_object(
      'id', b.id,
      'slug', b.slug,
      'business_name', b.name
    ),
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
  FROM public.businesses b
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '')
  LIMIT 1;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text)
  IS 'Returns only the public business name/slug and active service catalogue. No tenant tables are directly readable by anon.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_service_id uuid,
  p_slot_starts timestamptz[],
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE(slot_start timestamptz, available boolean)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
BEGIN
  IF COALESCE(cardinality(p_slot_starts), 0) > 42 THEN
    RAISE EXCEPTION 'too many requested time slots' USING ERRCODE = '22023';
  END IF;

  SELECT b.id, s.duration_minutes
    INTO v_business_id, v_duration
  FROM public.businesses b
  JOIN public.services s ON s.business_id = b.id
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '')
    AND s.id = p_service_id
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking service not found' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT candidate.slot_start,
    NOT EXISTS (
      SELECT 1
      FROM public.appointments a
      WHERE a.business_id = v_business_id
        AND a.status IN ('confirmed', 'pending')
        AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
        AND a.start_time < candidate.slot_start + make_interval(mins => COALESCE(v_duration, 60))
        AND a.end_time > candidate.slot_start
    ) AS available
  FROM unnest(COALESCE(p_slot_starts, ARRAY[]::timestamptz[])) AS candidate(slot_start)
  ORDER BY candidate.slot_start;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[], uuid)
  IS 'Returns only requested slot availability booleans; never exposes appointment rows, client identifiers, booking references, notes, or customer data.';

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[], uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[], uuid) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
