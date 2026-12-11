-- Keep public booking availability business-scoped and data-minimal.
-- Anonymous clients may ask whether a published business has a busy interval,
-- but must not be able to enumerate appointment rows or staff identifiers.

DROP POLICY IF EXISTS public_booking_availability_read ON public.appointments;

-- Remove both table-level and the column-level grants introduced for the
-- earlier client-side availability query. The RPC below is the only public
-- availability read path.
REVOKE SELECT ON TABLE public.appointments FROM PUBLIC, anon;
REVOKE SELECT (business_id, start_time, end_time, staff_id, status)
  ON TABLE public.appointments FROM PUBLIC, anon;

-- The public RPC is SECURITY INVOKER. Its narrowly scoped helper lives in
-- the non-exposed private schema, so the Data API exposes only the wrapper.
-- Guest booking is intentionally unauthenticated; the helper therefore
-- validates the published slug, one-day bounds and optional staff membership,
-- and returns only busy intervals with no customer or appointment identifiers.
CREATE SCHEMA IF NOT EXISTS private;
GRANT USAGE ON SCHEMA private TO anon, authenticated;

-- The anonymous schema usage above must not make other private helpers
-- callable through inherited PUBLIC function privileges.
ALTER DEFAULT PRIVILEGES IN SCHEMA private REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.can_access_business(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION private.get_public_booking_availability_impl(
  p_business_slug TEXT,
  p_day_start TIMESTAMPTZ,
  p_day_end TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (start_time TIMESTAMPTZ, end_time TIMESTAMPTZ)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
BEGIN
  IF p_business_slug IS NULL
     OR length(btrim(p_business_slug)) NOT BETWEEN 1 AND 120
     OR p_day_start IS NULL
     OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end - p_day_start < interval '22 hours'
     OR p_day_end - p_day_start > interval '26 hours' THEN
    RAISE EXCEPTION 'invalid booking availability request'
      USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
    AND b.slug IS NOT NULL
    AND btrim(b.slug) <> ''
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN;
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(st.is_active, true)
      AND COALESCE(st.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member not available'
      USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start;
END;
$function$;

REVOKE ALL ON FUNCTION private.get_public_booking_availability_impl(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.get_public_booking_availability_impl(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug TEXT,
  p_day_start TIMESTAMPTZ,
  p_day_end TIMESTAMPTZ,
  p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (start_time TIMESTAMPTZ, end_time TIMESTAMPTZ)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $function$
  SELECT busy.start_time, busy.end_time
  FROM private.get_public_booking_availability_impl(
    p_business_slug,
    p_day_start,
    p_day_end,
    p_staff_id
  ) AS busy;
$function$;

REVOKE ALL ON FUNCTION public.get_public_booking_availability(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  TO anon, authenticated;

COMMENT ON FUNCTION public.get_public_booking_availability(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, UUID)
  IS 'Public, invoker-rights booking RPC. Returns only busy time intervals for one published business and one local day.';

NOTIFY pgrst, 'reload schema';
