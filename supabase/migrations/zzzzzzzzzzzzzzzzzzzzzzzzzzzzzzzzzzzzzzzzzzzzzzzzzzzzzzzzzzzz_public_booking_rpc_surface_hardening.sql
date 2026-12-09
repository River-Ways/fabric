-- Public booking surface hardening.
-- Public visitors may discover a business and book through narrow SECURITY DEFINER
-- RPCs; they must not read or write tenant booking tables directly.
BEGIN;

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE public.businesses FROM anon';
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE public.clients FROM anon';
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE public.services FROM anon';
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE public.staff FROM anon';
    EXECUTE 'REVOKE ALL PRIVILEGES ON TABLE public.appointments FROM anon';
  END IF;
END
$$;

-- Keep privileged implementation details outside PostgREST's exposed public schema.
-- Only the narrow public forwarding RPCs below are granted to anon/authenticated.
CREATE SCHEMA IF NOT EXISTS avenize_private;
REVOKE ALL ON SCHEMA avenize_private FROM PUBLIC;

CREATE OR REPLACE FUNCTION avenize_private.get_public_booking_catalog_by_slug(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_business public.businesses%ROWTYPE;
BEGIN
  IF p_business_slug IS NULL OR btrim(p_business_slug) = '' THEN
    RETURN NULL;
  END IF;

  SELECT b.* INTO v_business
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
  LIMIT 1;

  IF NOT FOUND OR NOT COALESCE((to_jsonb(v_business)->>'is_active')::boolean, true) THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'business', jsonb_build_object(
      'id', v_business.id,
      'slug', v_business.slug,
      'business_name', COALESCE(to_jsonb(v_business)->>'business_name', to_jsonb(v_business)->>'name', 'Business')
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
      WHERE s.business_id = v_business.id
        AND COALESCE(s.is_active, true) = true
    ), '[]'::jsonb)
  );
END;
$$;

CREATE OR REPLACE FUNCTION avenize_private.get_public_booking_availability_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz, staff_id uuid)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_day_start IS NULL OR p_day_end IS NULL
    OR p_day_end <= p_day_start
    OR p_day_end - p_day_start > interval '26 hours' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
    AND COALESCE((to_jsonb(b)->>'is_active')::boolean, true) = true;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(
        NULLIF(to_jsonb(st)->>'is_active', '')::boolean,
        NULLIF(to_jsonb(st)->>'active', '')::boolean,
        true
      ) = true
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time, a.staff_id
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id);
END;
$$;

CREATE OR REPLACE FUNCTION avenize_private.book_appointment_by_slug(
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
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $book$
DECLARE
  v_business_id uuid;
  v_duration integer;
  v_client_id uuid;
  v_end timestamptz;
  v_ref text;
  v_appointment_id uuid;
BEGIN
  IF p_name IS NULL OR length(btrim(p_name)) < 2 OR length(btrim(p_name)) > 160
    OR p_email IS NULL OR length(btrim(p_email)) < 3 OR length(btrim(p_email)) > 254
    OR position('@' in btrim(p_email)) < 2 THEN
    RAISE EXCEPTION 'valid name and email are required' USING ERRCODE = '22023';
  END IF;
  IF p_phone IS NOT NULL AND length(btrim(p_phone)) > 40 THEN
    RAISE EXCEPTION 'phone number is too long' USING ERRCODE = '22023';
  END IF;
  IF p_notes IS NOT NULL AND length(p_notes) > 1000 THEN
    RAISE EXCEPTION 'booking notes are too long' USING ERRCODE = '22023';
  END IF;
  IF p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'booking time must be in the future' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = lower(btrim(p_business_slug))
    AND COALESCE((to_jsonb(b)->>'is_active')::boolean, true) = true;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true) = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(
        NULLIF(to_jsonb(st)->>'is_active', '')::boolean,
        NULLIF(to_jsonb(st)->>'active', '')::boolean,
        true
      ) = true
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- Serialize booking attempts per business/day so concurrent callers cannot
  -- both pass the overlap check and claim the same slot.
  PERFORM pg_advisory_xact_lock(
    hashtextextended(v_business_id::text, 0)
  );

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
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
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
    p_start_time, v_end, 'confirmed', NULLIF(btrim(p_notes), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$book$;

-- PostgREST exposes only these narrow forwarding functions. Their SECURITY
-- DEFINER context lets them call the non-exposed implementation schema without
-- granting anon direct access to that schema or to tenant tables.
CREATE OR REPLACE FUNCTION public.get_public_booking_catalog_by_slug(p_business_slug text)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, avenize_private
AS $wrap$
  SELECT avenize_private.get_public_booking_catalog_by_slug(p_business_slug);
$wrap$;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability_by_slug(
  p_business_slug text,
  p_service_id uuid,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz, staff_id uuid)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, avenize_private
AS $wrap$
  SELECT *
  FROM avenize_private.get_public_booking_availability_by_slug(
    p_business_slug, p_service_id, p_day_start, p_day_end, p_staff_id
  );
$wrap$;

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
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, avenize_private
AS $wrap$
  SELECT *
  FROM avenize_private.book_appointment_by_slug(
    p_business_slug, p_service_id, p_name, p_email,
    p_start_time, p_phone, p_notes, p_staff_id
  );
$wrap$;

-- Revoke the default PUBLIC execute grant before granting only the public
-- booking RPCs required by the anonymous booking journey.
REVOKE ALL ON FUNCTION avenize_private.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION avenize_private.get_public_booking_catalog_by_slug(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION avenize_private.get_public_booking_availability_by_slug(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_catalog_by_slug(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_catalog_by_slug(text) TO anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, timestamptz, timestamptz, uuid) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_catalog_by_slug(text) TO authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.get_public_booking_availability_by_slug(text, uuid, timestamptz, timestamptz, uuid) TO authenticated';
  END IF;
END
$$;

COMMIT;

NOTIFY pgrst, 'reload schema';
