-- Public booking must not read or write tenant tables directly as anon.
-- The tokenless public surface is now a small set of SECURITY DEFINER RPCs
-- which return only booking-page fields and availability intervals.
--
-- The old policies exposed every appointment with a non-null reference,
-- allowed arbitrary client INSERT/UPDATE, and exposed every active service.
-- Those paths are obsolete: PublicAppointments calls the scoped RPCs below.

DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "clients_public_update" ON public.clients;

-- Public booking is not a reason to make the entire active service catalog
-- anonymously queryable. Authenticated members retain business-scoped access.
DROP POLICY IF EXISTS "services_business_select" ON public.services;
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "services_business_modify" ON public.services;
CREATE POLICY "services_business_modify" ON public.services
  FOR ALL TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

-- Keep business-member access, but never grant the anonymous role table access.
DROP POLICY IF EXISTS "clients_business_select" ON public.clients;
CREATE POLICY "clients_business_select" ON public.clients
  FOR SELECT TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "clients_business_modify" ON public.clients;
CREATE POLICY "clients_business_modify" ON public.clients
  FOR ALL TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "appointments_business_select" ON public.appointments;
CREATE POLICY "appointments_business_select" ON public.appointments
  FOR SELECT TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS "appointments_business_modify" ON public.appointments;
CREATE POLICY "appointments_business_modify" ON public.appointments
  FOR ALL TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id = (SELECT business_id FROM public.get_current_staff()));

-- Explicitly remove all anonymous table privileges. Individual REVOKEs are
-- retained as machine-readable evidence for the public-surface security gate.
REVOKE ALL ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE ALL ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE ALL ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE ALL ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE ALL ON TABLE public.staff FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;

CREATE OR REPLACE FUNCTION public.get_public_booking_business(p_business_slug text)
RETURNS TABLE(id uuid, business_name text, slug text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
  SELECT b.id, b.name, b.slug
  FROM public.businesses b
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '')
  LIMIT 1;
$function$;

CREATE OR REPLACE FUNCTION public.get_public_booking_services(p_business_slug text)
RETURNS TABLE(
  id uuid,
  name text,
  description text,
  duration_minutes integer,
  price numeric,
  color text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
  SELECT s.id, s.name, s.description, s.duration_minutes, s.price, s.color
  FROM public.services s
  JOIN public.businesses b ON b.id = s.business_id
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '')
    AND s.is_active IS TRUE
  ORDER BY s.name;
$function$;

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text,
  p_day_start timestamptz,
  p_day_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE(start_time timestamptz, end_time timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  IF p_day_start IS NULL OR p_day_end IS NULL
     OR p_day_end <= p_day_start
     OR p_day_end <= NOW() - interval '1 minute'
     OR p_day_start > NOW() + interval '365 days'
     OR p_day_end > p_day_start + interval '27 hours' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '');

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member is not available for this business' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_day_end
    AND a.end_time > p_day_start
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id);
END;
$function$;

-- Tighten the existing write RPC while retaining its frontend-compatible
-- signature. The RPC is the sole anonymous write path for public bookings.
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
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_name IS NULL OR BTRIM(p_name) = '' OR LENGTH(BTRIM(p_name)) > 120
     OR p_email IS NULL OR LENGTH(BTRIM(p_email)) > 254
     OR BTRIM(p_email) !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}$'
     OR p_start_time IS NULL OR p_start_time <= NOW()
     OR p_start_time > NOW() + INTERVAL '365 days'
     OR LENGTH(COALESCE(p_phone, '')) > 40
     OR LENGTH(COALESCE(p_notes, '')) > 1000 THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id
  FROM public.businesses b
  WHERE b.slug = NULLIF(BTRIM(p_business_slug), '');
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
    SELECT 1 FROM public.staff s
    WHERE s.id = p_staff_id
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, s.active, true)
  ) THEN
    RAISE EXCEPTION 'staff member is not available for this business' USING ERRCODE = '22023';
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
  VALUES (v_business_id, BTRIM(p_name), LOWER(BTRIM(p_email)), NULLIF(BTRIM(COALESCE(p_phone, '')), ''))
  ON CONFLICT (business_id, email)
  DO UPDATE SET business_name = EXCLUDED.business_name,
                phone = COALESCE(EXCLUDED.phone, public.clients.phone)
  RETURNING id INTO v_client_id;

  v_ref := 'APT-' || UPPER(SUBSTR(REPLACE(gen_random_uuid()::text, '-', ''), 1, 8));

  INSERT INTO public.appointments (
    business_id, client_id, service_id, staff_id,
    start_time, end_time, status, notes, booking_reference
  )
  VALUES (
    v_business_id, v_client_id, p_service_id, p_staff_id,
    p_start_time, v_end, 'confirmed', NULLIF(BTRIM(COALESCE(p_notes, '')), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_public_booking_business(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_services(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC;

DO $grants$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    GRANT EXECUTE ON FUNCTION public.get_public_booking_business(text) TO anon;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_services(text) TO anon;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid) TO anon;
    GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.get_public_booking_business(text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_services(text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, timestamptz, timestamptz, uuid) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO authenticated;
  END IF;
END
$grants$;

NOTIFY pgrst, 'reload schema';
