-- Public booking is exposed through narrow SECURITY DEFINER RPCs.
-- Anonymous clients never receive direct access to tenant booking tables.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_public_booking_page_by_slug(p_business_slug text)
RETURNS TABLE (
  business_slug text,
  business_name text,
  services jsonb
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO pg_catalog, public, pg_temp
AS $function$
  SELECT
    b.slug,
    b.name,
    COALESCE(
      (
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
        FROM public.services AS s
        WHERE s.business_id = b.id
          AND s.is_active IS TRUE
      ),
      '[]'::jsonb
    )
  FROM public.businesses AS b
  WHERE b.slug = NULLIF(btrim(p_business_slug), '');
$function$;

COMMENT ON FUNCTION public.get_public_booking_page_by_slug(text) IS
  'Public booking page read API. Returns only business slug/name and active service display fields; never returns clients, staff or appointment records.';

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
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_duration integer;
  v_min_slot timestamptz;
  v_max_slot timestamptz;
BEGIN
  IF p_business_slug IS NULL
     OR length(btrim(p_business_slug)) = 0
     OR p_service_id IS NULL
     OR p_slot_starts IS NULL
     OR cardinality(p_slot_starts) = 0
     OR cardinality(p_slot_starts) > 17
     OR array_position(p_slot_starts, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'invalid availability request' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses AS b
  WHERE b.slug = btrim(p_business_slug);

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services AS s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.staff AS st
       WHERE st.id = p_staff_id
         AND st.business_id = v_business_id
     ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  SELECT min(candidate.slot_start), max(candidate.slot_start)
    INTO v_min_slot, v_max_slot
  FROM unnest(p_slot_starts) AS candidate(slot_start);

  IF v_max_slot - v_min_slot > interval '24 hours'
     OR v_max_slot > now() + interval '365 days' THEN
    RAISE EXCEPTION 'availability request is outside the allowed window' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT
    (candidate.ordinality - 1)::integer,
    CASE
      WHEN candidate.slot_start > now() THEN NOT EXISTS (
        SELECT 1
        FROM public.appointments AS a
        WHERE a.business_id = v_business_id
          AND a.status IN ('confirmed', 'pending')
          AND (
            p_staff_id IS NULL
            OR a.staff_id IS NULL
            OR a.staff_id = p_staff_id
          )
          AND a.start_time < candidate.slot_start + make_interval(mins => v_duration)
          AND a.end_time > candidate.slot_start
      )
      ELSE false
    END
  FROM unnest(p_slot_starts) WITH ORDINALITY AS candidate(slot_start, ordinality)
  ORDER BY candidate.ordinality;
END;
$function$;

COMMENT ON FUNCTION public.get_public_booking_slots_by_slug(text, uuid, timestamptz[], uuid) IS
  'Returns only zero-based slot indexes and availability booleans. Appointment rows, customer details and booking references remain private.';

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
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_duration integer;
  v_client_id uuid;
  v_end timestamptz;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF p_name IS NULL OR length(btrim(p_name)) = 0 OR length(btrim(p_name)) > 120
     OR p_email IS NULL OR length(btrim(p_email)) < 3 OR length(btrim(p_email)) > 254
     OR position('@' IN btrim(p_email)) < 2 THEN
    RAISE EXCEPTION 'valid name and email are required' USING ERRCODE = '22023';
  END IF;

  IF p_phone IS NOT NULL AND length(btrim(p_phone)) > 40 THEN
    RAISE EXCEPTION 'phone is too long' USING ERRCODE = '22023';
  END IF;

  IF p_notes IS NOT NULL AND length(p_notes) > 2000 THEN
    RAISE EXCEPTION 'booking notes are too long' USING ERRCODE = '22023';
  END IF;

  IF p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'booking time must be in the future' USING ERRCODE = '22023';
  END IF;

  IF p_start_time > now() + interval '365 days' THEN
    RAISE EXCEPTION 'booking time is outside the allowed window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses AS b
  WHERE b.slug = NULLIF(btrim(p_business_slug), '');

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  -- Serialize all booking writes for one business so concurrent requests
  -- cannot both pass the overlap check and claim the same slot.
  PERFORM 1
  FROM public.businesses AS b
  WHERE b.id = v_business_id
  FOR UPDATE;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services AS s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND s.is_active IS TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.staff AS st
       WHERE st.id = p_staff_id
         AND st.business_id = v_business_id
     ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  IF EXISTS (
    SELECT 1
    FROM public.appointments AS a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (
        p_staff_id IS NULL
        OR a.staff_id IS NULL
        OR a.staff_id = p_staff_id
      )
      AND a.start_time < v_end
      AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (
    v_business_id,
    btrim(p_name),
    lower(btrim(p_email)),
    NULLIF(btrim(p_phone), '')
  )
  ON CONFLICT (business_id, email)
  DO UPDATE SET
    business_name = EXCLUDED.business_name,
    phone = COALESCE(EXCLUDED.phone, public.clients.phone)
  RETURNING id INTO v_client_id;

  v_ref := 'APT-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));

  INSERT INTO public.appointments (
    business_id, client_id, service_id, staff_id,
    start_time, end_time, status, notes, booking_reference
  )
  VALUES (
    v_business_id, v_client_id, p_service_id, p_staff_id,
    p_start_time, v_end, 'confirmed', NULLIF(btrim(p_notes), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$function$;

COMMENT ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) IS
  'Public booking write API. Serializes by business, validates slug/service/staff/time/input, checks overlap, upserts the client and inserts the appointment atomically.';

-- Remove every broad anonymous policy left by the original direct-table flow.
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;

-- Active services are no longer globally visible to authenticated members of
-- other businesses. The public booking RPC above is the only public read path.
DROP POLICY IF EXISTS "services_business_select" ON public.services;
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

-- Explicitly revoke inherited and direct anonymous table privileges.
REVOKE ALL ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.appointments FROM anon, PUBLIC;
REVOKE DELETE ON TABLE public.appointments FROM anon, PUBLIC;

REVOKE ALL ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.businesses FROM anon, PUBLIC;
REVOKE DELETE ON TABLE public.businesses FROM anon, PUBLIC;

REVOKE ALL ON TABLE public.clients FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.clients FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.clients FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.clients FROM anon, PUBLIC;
REVOKE DELETE ON TABLE public.clients FROM anon, PUBLIC;

REVOKE ALL ON TABLE public.services FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.services FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.services FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.services FROM anon, PUBLIC;
REVOKE DELETE ON TABLE public.services FROM anon, PUBLIC;

REVOKE ALL ON TABLE public.staff FROM anon, PUBLIC;
REVOKE SELECT ON TABLE public.staff FROM anon, PUBLIC;
REVOKE INSERT ON TABLE public.staff FROM anon, PUBLIC;
REVOKE UPDATE ON TABLE public.staff FROM anon, PUBLIC;
REVOKE DELETE ON TABLE public.staff FROM anon, PUBLIC;

REVOKE ALL ON FUNCTION public.get_public_booking_page_by_slug(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page_by_slug(text) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.get_public_booking_slots_by_slug(text, uuid, timestamptz[], uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_slots_by_slug(text, uuid, timestamptz[], uuid) TO anon, authenticated;

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
