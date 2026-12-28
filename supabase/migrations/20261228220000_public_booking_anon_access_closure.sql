-- Public booking anonymous-access closure.
--
-- The public booking UI now uses two narrow SECURITY DEFINER RPCs:
--   * get_public_booking_page returns only a business label and active service fields.
--   * get_public_booking_availability returns slot booleans, never appointment rows.
--
-- Remove legacy broad table policies and anon table grants. Public booking writes
-- remain behind book_appointment_by_slug, which validates tenant-scoped inputs.

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

REVOKE SELECT ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.services FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.staff FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.clients FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.clients FROM anon, PUBLIC;

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_business_name text;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) = 0 OR length(btrim(p_business_slug)) > 128 THEN
    RETURN NULL;
  END IF;

  SELECT b.id, b.business_name
    INTO v_business_id, v_business_name
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'business_name', v_business_name,
      'slug', btrim(p_business_slug)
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
      WHERE s.business_id = v_business_id
        AND s.is_active = true
    ), '[]'::jsonb)
  );
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text)
  IS 'Returns only the public business label and active service catalog for a single slug; no tenant row or staff/client data is exposed.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_service_id uuid,
  p_start_times timestamptz[]
)
RETURNS TABLE (slot_index integer, available boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) = 0 OR length(btrim(p_business_slug)) > 128 THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;
  IF p_start_times IS NULL OR cardinality(p_start_times) = 0 OR cardinality(p_start_times) > 64 THEN
    RAISE EXCEPTION 'invalid availability request' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT
    (candidate.ordinality - 1)::integer AS slot_index,
    CASE
      WHEN candidate.slot_start IS NULL OR candidate.slot_start <= now() THEN false
      ELSE NOT EXISTS (
        SELECT 1
        FROM public.appointments a
        WHERE a.business_id = v_business_id
          AND a.status IS DISTINCT FROM 'cancelled'
          AND a.start_time < candidate.slot_start + make_interval(mins => COALESCE(v_duration, 60))
          AND a.end_time > candidate.slot_start
      )
    END AS available
  FROM unnest(p_start_times) WITH ORDINALITY AS candidate(slot_start, ordinality)
  ORDER BY candidate.ordinality;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[])
  IS 'Returns only per-slot availability booleans for an active service; appointment rows, references, clients and staff identifiers remain private.';

-- Keep public RPC execution explicit. Table access is not granted to anon.
REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz[]) TO anon, authenticated;

-- Harden the existing write RPC against a caller assigning a staff member from
-- a different tenant. The public page currently leaves staff unassigned, but
-- the RPC must enforce the boundary independently of its caller.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_name text,
  p_email text,
  p_start_time timestamptz,
  p_phone text DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (booking_reference text, appointment_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_duration integer;
  v_client_id uuid;
  v_end timestamptz;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' OR length(btrim(p_business_slug)) > 128
     OR p_name IS NULL OR btrim(p_name) = '' OR length(btrim(p_name)) > 200
     OR p_email IS NULL OR btrim(p_email) = '' OR length(btrim(p_email)) > 254
     OR p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'valid business, name, email and future start time are required' USING ERRCODE = '22023';
  END IF;
  IF (p_phone IS NOT NULL AND length(p_phone) > 40)
     OR (p_notes IS NOT NULL AND length(p_notes) > 2000) THEN
    RAISE EXCEPTION 'booking contact details exceed allowed lengths' USING ERRCODE = '22023';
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
    AND s.is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;
  IF COALESCE(v_duration, 60) <= 0 OR COALESCE(v_duration, 60) > 1440 THEN
    RAISE EXCEPTION 'service duration is invalid' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'staff member is not available for this business' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- Serialize public bookings for this business before checking overlap. Without
  -- a transaction lock, two simultaneous requests can both pass the EXISTS
  -- check and insert overlapping appointments.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

  IF EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IS DISTINCT FROM 'cancelled'
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end
      AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  -- Reuse an existing client without letting an anonymous visitor overwrite
  -- another customer's identity or contact details merely by supplying their email.
  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), p_phone)
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients c
    WHERE c.business_id = v_business_id
      AND c.email = lower(btrim(p_email))
    LIMIT 1;
  END IF;
  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'client record could not be resolved' USING ERRCODE = '23503';
  END IF;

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

COMMENT ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)
  IS 'Public booking write path. Validates inputs, serializes per-business booking writes, prevents overlapping appointments, reuses client rows without overwriting existing identity details, and inserts the appointment.';

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
