-- Public booking is authenticated-only, rate-limited per user and tenant-safe.
-- It must never overwrite an existing client's identity/contact details or
-- attach an appointment to a staff member from another business.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(p_business_slug text, p_service_id uuid, p_name text, p_email text, p_start_time timestamp with time zone, p_phone text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_staff_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(booking_reference text, appointment_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
  v_rate_allowed BOOLEAN;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  v_rate_allowed := public.check_edge_rate_limit(
    'appointment-booking-user:' || auth.uid()::text,
    'appointment_booking', 5, 60
  );
  IF v_rate_allowed IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Too many booking attempts. Try again shortly.' USING ERRCODE = 'P0001';
  END IF;

  IF p_name IS NULL OR btrim(p_name) = '' OR length(btrim(p_name)) > 120
     OR p_email IS NULL OR btrim(p_email) = '' OR length(btrim(p_email)) > 254
     OR position('@' in p_email) < 2
     OR (p_phone IS NOT NULL AND length(p_phone) > 40)
     OR (p_notes IS NOT NULL AND length(p_notes) > 2000)
     OR p_business_slug IS NULL OR length(btrim(p_business_slug)) > 120 THEN
    RAISE EXCEPTION 'booking details are invalid' USING ERRCODE = '22023';
  END IF;
  IF p_start_time IS NULL OR p_start_time <= now() THEN
    RAISE EXCEPTION 'appointment start time must be in the future' USING ERRCODE = '22023';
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
    AND s.is_active = TRUE;
  IF NOT FOUND OR v_duration IS NULL OR v_duration <= 0 THEN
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

  -- Defensive double-booking guard (mirrors the page's availability check):
  -- an overlapping confirmed/pending appointment for the same business (and
  -- the same staff member when one is chosen) blocks the slot.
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

  -- Upsert the client by (business_id, email) — repeat bookers reuse their row.
  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), p_phone)
  ON CONFLICT (business_id, email) DO NOTHING
  RETURNING id INTO v_client_id;

  IF v_client_id IS NULL THEN
    SELECT id INTO v_client_id
    FROM public.clients
    WHERE business_id = v_business_id
      AND email = lower(btrim(p_email));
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
$function$;
