-- Public booking privilege closure.
--
-- The public booking UI now reads its minimal catalogue and slot availability
-- through SECURITY DEFINER RPCs. Booking writes already use
-- book_appointment_by_slug. Direct anonymous table access is not required.
--
-- The old table policies were broader than the public booking use case:
-- appointments_public_select_by_ref exposed every appointment with a reference,
-- while clients_public_insert/update allowed direct anonymous contact writes.
-- Remove those paths and revoke anonymous table privileges. Authenticated
-- business users retain their own explicit grants and tenant RLS policies.

DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;

REVOKE ALL ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;

REVOKE ALL ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM anon;

REVOKE ALL ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;

REVOKE ALL ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM anon;

REVOKE ALL ON TABLE public.staff FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM anon;

-- Minimal public booking page: business display name plus active service
-- fields needed to render the booking form. No client or appointment data.
CREATE OR REPLACE FUNCTION public.get_public_booking_page_by_slug(p_business_slug text)
RETURNS TABLE (
  business_slug text,
  business_name text,
  services jsonb
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    b.slug,
    b.name,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'id', s.id,
          'name', s.name,
          'description', s.description,
          'duration_minutes', s.duration_minutes,
          'price', s.price,
          'color', s.color
        ) ORDER BY s.name
      ) FILTER (WHERE s.id IS NOT NULL),
      '[]'::jsonb
    )
  FROM public.businesses b
  LEFT JOIN public.services s
    ON s.business_id = b.id
   AND s.is_active IS TRUE
  WHERE p_business_slug IS NOT NULL
    AND b.slug = btrim(p_business_slug)
  GROUP BY b.id, b.slug, b.name;
$$;

REVOKE ALL ON FUNCTION public.get_public_booking_page_by_slug(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page_by_slug(text) TO anon, authenticated;

-- Availability is computed inside the database. The caller receives only an
-- ordinal and boolean, never appointment intervals or identifying metadata.
CREATE OR REPLACE FUNCTION public.get_public_booking_slots_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_slot_starts timestamptz[],
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (slot_index integer, available boolean)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF p_slot_starts IS NULL
     OR cardinality(p_slot_starts) < 1
     OR cardinality(p_slot_starts) > 17
     OR array_position(p_slot_starts, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'invalid slot request' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug);

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT
    (candidate.ordinality - 1)::integer,
    candidate.slot_start > now()
    AND NOT EXISTS (
      SELECT 1
      FROM public.appointments a
      WHERE a.business_id = v_business_id
        AND a.status IN ('confirmed', 'pending')
        AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
        AND a.start_time < candidate.slot_start + make_interval(mins => v_duration)
        AND a.end_time > candidate.slot_start
    )
  FROM unnest(p_slot_starts) WITH ORDINALITY AS candidate(slot_start, ordinality)
  ORDER BY candidate.ordinality;
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_booking_slots_by_slug(text, uuid, timestamptz[], uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_slots_by_slug(text, uuid, timestamptz[], uuid) TO anon, authenticated;

-- Retain the existing public write contract, but close two server-side gaps:
-- reject past starts and prevent assigning an appointment to another tenant's
-- staff member. The overlap check remains authoritative at commit time.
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
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_name IS NULL OR btrim(p_name) = '' OR p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'name and email are required' USING ERRCODE = '22023';
  END IF;

  IF p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'booking time must be in the future' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = p_business_slug;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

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

  IF EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end
      AND a.end_time > p_start_time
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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
