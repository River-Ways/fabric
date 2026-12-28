-- Public booking read isolation.
-- Anonymous clients receive only the minimal public booking catalogue and
-- occupied time windows through narrowly scoped SECURITY DEFINER functions.
-- They do not receive direct table privileges or broad row-level access.

CREATE OR REPLACE FUNCTION public.get_public_booking_page_by_slug(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_result jsonb;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RETURN NULL;
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN NULL;
  END IF;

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
      WHERE s.business_id = b.id AND s.is_active = TRUE
    ), '[]'::jsonb)
  )
  INTO v_result
  FROM public.businesses b
  WHERE b.id = v_business_id;

  RETURN v_result;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_page_by_slug(text)
  IS 'Returns only a business public name/slug and active service catalogue for a public booking page. No direct anon table access.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_date date,
  p_staff_id uuid DEFAULT NULL,
  p_timezone text DEFAULT 'UTC'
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
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' OR p_date IS NULL THEN
    RAISE EXCEPTION 'booking page and date are required' USING ERRCODE = '22023';
  END IF;

  IF p_timezone IS NULL OR NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_timezone_names tz WHERE tz.name = p_timezone
  ) THEN
    RAISE EXCEPTION 'valid booking timezone is required' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id
      AND s.business_id = v_business_id
      AND s.is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id, a.status
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < ((p_date + 1)::timestamp AT TIME ZONE p_timezone)
    AND a.end_time > (p_date::timestamp AT TIME ZONE p_timezone)
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id);
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, date, uuid, text)
  IS 'Returns occupied appointment windows for one active service, business slug and date; exposes no client or appointment identifiers.';

-- Retire the legacy anonymous policies. Public booking now goes through
-- the narrowly-scoped RPCs above; these row policies exposed tenant tables.
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

-- Keep explicit, auditable anon revokes in the migration itself. These are
-- intentionally separate from the PUBLIC revoke below because PUBLIC and
-- anon are distinct grantees in PostgreSQL ACLs.
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

-- Remove both direct role grants and inherited PUBLIC grants. Authenticated
-- business users retain their own grants; the public booking surface uses RPC.
REVOKE ALL ON TABLE public.appointments, public.businesses, public.clients,
  public.services, public.staff FROM PUBLIC;

REVOKE ALL ON FUNCTION public.get_public_booking_page_by_slug(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, date, uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.appointments, public.businesses, public.clients, public.services, public.staff FROM anon';
    EXECUTE 'REVOKE ALL ON FUNCTION public.get_public_booking_page_by_slug(text) FROM anon';
    EXECUTE 'REVOKE ALL ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, date, uuid, text) FROM anon';
    EXECUTE 'REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM anon';
    GRANT EXECUTE ON FUNCTION public.get_public_booking_page_by_slug(text) TO anon;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, date, uuid, text) TO anon;
    GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.get_public_booking_page_by_slug(text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, date, uuid, text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO authenticated;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
