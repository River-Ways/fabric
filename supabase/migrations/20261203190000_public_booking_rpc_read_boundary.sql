-- Close anonymous booking table exposure while retaining only public catalogue
-- and availability fields. All row access remains governed by RLS.
-- Public writes stay behind the existing atomic booking RPC, repaired below.
\set ON_ERROR_STOP on

-- Reconcile the legacy booking-client column with the live CRM contract. On a
-- fresh database migration 043 may create business_name; production already
-- has name. Keep name canonical without dropping the legacy column.
ALTER TABLE public.clients ADD COLUMN IF NOT EXISTS name TEXT;
DO $backfill$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'clients' AND column_name = 'business_name'
  ) THEN
    UPDATE public.clients
    SET name = COALESCE(NULLIF(name, ''), business_name)
    WHERE name IS NULL OR name = '';
  END IF;
END;
$backfill$;

-- Remove legacy policies that expose broad public service or booking rows.
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "services_business_select" ON public.services;

-- Narrow, row-scoped public catalogue access. Do not expose the businesses
-- billing/profile columns, client records, staff records, or booking references.
DROP POLICY IF EXISTS public_booking_catalog_read ON public.businesses;
CREATE POLICY public_booking_catalog_read ON public.businesses
  FOR SELECT TO anon
  USING (slug IS NOT NULL AND btrim(slug) <> '');

DROP POLICY IF EXISTS public_booking_services_read ON public.services;
CREATE POLICY public_booking_services_read ON public.services
  FOR SELECT TO anon
  USING (
    is_active IS TRUE
    AND EXISTS (
      SELECT 1 FROM public.businesses b
      WHERE b.id = services.business_id
        AND b.slug IS NOT NULL
        AND btrim(b.slug) <> ''
    )
  );

DROP POLICY IF EXISTS public_booking_availability_read ON public.appointments;
CREATE POLICY public_booking_availability_read ON public.appointments
  FOR SELECT TO anon
  USING (
    status IN ('confirmed', 'pending')
    AND EXISTS (
      SELECT 1 FROM public.businesses b
      WHERE b.id = appointments.business_id
        AND b.slug IS NOT NULL
        AND btrim(b.slug) <> ''
    )
  );

-- Remove broad table grants (including legacy default grants). Re-grant only
-- the columns required for public booking; RLS limits rows to published slugs.
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

-- Also remove any prior column-level SELECT grants; table-level REVOKE alone
-- does not revoke independently granted column privileges.
DO $revoke_column_grants$
DECLARE
  v_table TEXT;
  v_columns TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['appointments', 'businesses', 'clients', 'services', 'staff']
  LOOP
    SELECT string_agg(format('%I', column_name), ', ')
      INTO v_columns
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = v_table;

    IF v_columns IS NOT NULL THEN
      EXECUTE format(
        'REVOKE SELECT (%s) ON TABLE public.%I FROM anon',
        v_columns,
        v_table
      );
    END IF;
  END LOOP;
END;
$revoke_column_grants$;

GRANT SELECT (id, name, slug) ON TABLE public.businesses TO anon;
GRANT SELECT (id, business_id, name, description, duration_minutes, price, color, is_active)
  ON TABLE public.services TO anon;
GRANT SELECT (business_id, start_time, end_time, staff_id, status)
  ON TABLE public.appointments TO anon;

-- Repair the existing RPC in place against the canonical clients.name column,
-- validate staff ownership, and serialize slot checks per business.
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
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) NOT BETWEEN 1 AND 120
     OR p_service_id IS NULL
     OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 120
     OR p_email IS NULL OR length(btrim(p_email)) NOT BETWEEN 3 AND 254
     OR p_email !~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     OR p_start_time IS NULL OR p_start_time <= now()
     OR (p_phone IS NOT NULL AND length(btrim(p_phone)) > 40)
     OR (p_phone IS NOT NULL AND btrim(p_phone) !~ '^[+0-9() .-]*$')
     OR (p_notes IS NOT NULL AND length(p_notes) > 1000)
     OR (p_notes IS NOT NULL AND p_notes ~ '[[:cntrl:]]') THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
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
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(st.is_active, true)
      AND COALESCE(st.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- A per-business transaction lock prevents concurrent requests from both
  -- passing the overlap check and creating a double booking.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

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

  -- Anonymous booking must never be able to overwrite an existing CRM
  -- contact's identity or phone by submitting a booking with the same email.
  -- Resolve case-insensitively first so legacy mixed-case emails are reused too.
  -- The business-scoped advisory lock serializes this insert-or-read sequence.
  SELECT c.id INTO v_client_id
  FROM public.clients c
  WHERE c.business_id = v_business_id
    AND lower(c.email) = lower(btrim(p_email))
  LIMIT 1;

  IF v_client_id IS NULL THEN
    INSERT INTO public.clients (business_id, name, email, phone)
    VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
    ON CONFLICT (business_id, email) DO NOTHING
    RETURNING id INTO v_client_id;
  END IF;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients c
    WHERE c.business_id = v_business_id
      AND lower(c.email) = lower(btrim(p_email))
    LIMIT 1;
  END IF;

  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'could not resolve booking contact' USING ERRCODE = '40001';
  END IF;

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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
)
     OR (p_notes IS NOT NULL AND length(p_notes) > 1000)
     OR (p_notes IS NOT NULL AND p_notes ~ '[[:cntrl:]]') THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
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
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(st.is_active, true)
      AND COALESCE(st.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- A per-business transaction lock prevents concurrent requests from both
  -- passing the overlap check and creating a double booking.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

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

  -- Anonymous booking must never be able to overwrite an existing CRM
  -- contact's identity or phone by submitting a booking with the same email.
  -- The business-scoped advisory lock serializes this insert-or-read sequence.
  INSERT INTO public.clients (business_id, name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients c
    WHERE c.business_id = v_business_id
      AND lower(c.email) = lower(btrim(p_email))
    LIMIT 1;
  END IF;

  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'could not resolve booking contact' USING ERRCODE = '40001';
  END IF;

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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
)
     OR (p_notes IS NOT NULL AND length(p_notes) > 1000)
     OR (p_notes IS NOT NULL AND p_notes ~ '[[:cntrl:]]') THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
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
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(st.is_active, true)
      AND COALESCE(st.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- A per-business transaction lock prevents concurrent requests from both
  -- passing the overlap check and creating a double booking.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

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

  -- Anonymous booking must never be able to overwrite an existing CRM
  -- contact's identity or phone by submitting a booking with the same email.
  -- The business-scoped advisory lock serializes this insert-or-read sequence.
  INSERT INTO public.clients (business_id, name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients c
    WHERE c.business_id = v_business_id
      AND lower(c.email) = lower(btrim(p_email))
    LIMIT 1;
  END IF;

  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'could not resolve booking contact' USING ERRCODE = '40001';
  END IF;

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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
)
     OR (p_notes IS NOT NULL AND length(p_notes) > 1000)
     OR (p_notes IS NOT NULL AND p_notes ~ '[[:cntrl:]]') THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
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
    WHERE st.id = p_staff_id
      AND st.business_id = v_business_id
      AND COALESCE(st.is_active, true)
      AND COALESCE(st.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member not available' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));

  -- A per-business transaction lock prevents concurrent requests from both
  -- passing the overlap check and creating a double booking.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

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

  -- Anonymous booking must never be able to overwrite an existing CRM
  -- contact's identity or phone by submitting a booking with the same email.
  -- The business-scoped advisory lock serializes this insert-or-read sequence.
  INSERT INTO public.clients (business_id, name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), NULLIF(btrim(p_phone), ''))
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT c.id INTO v_client_id
    FROM public.clients c
    WHERE c.business_id = v_business_id
      AND lower(c.email) = lower(btrim(p_email))
    LIMIT 1;
  END IF;

  IF v_client_id IS NULL THEN
    RAISE EXCEPTION 'could not resolve booking contact' USING ERRCODE = '40001';
  END IF;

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

REVOKE ALL ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
