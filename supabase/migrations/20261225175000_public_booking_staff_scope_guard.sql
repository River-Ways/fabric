-- Harden the public booking write RPC against cross-tenant staff-id tampering.
\set ON_ERROR_STOP on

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
AS $$
DECLARE
  v_business_id UUID;
  v_duration INTEGER;
  v_client_id UUID;
  v_end TIMESTAMPTZ;
  v_ref TEXT;
  v_appointment_id UUID;
BEGIN
  IF p_name IS NULL OR length(btrim(p_name)) = 0 OR length(p_name) > 200
     OR p_email IS NULL OR length(btrim(p_email)) = 0 OR length(p_email) > 320
     OR p_start_time IS NULL OR (p_notes IS NOT NULL AND length(p_notes) > 2000)
     OR (p_phone IS NOT NULL AND length(p_phone) > 40) THEN
    RAISE EXCEPTION 'invalid booking details' USING ERRCODE = '22023';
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
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  -- The browser controls are not an authorization boundary: verify that any
  -- submitted staff ID belongs to the business selected by the public slug.
  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff st
    WHERE st.id = p_staff_id AND st.business_id = v_business_id
      AND COALESCE(st.is_active, st.active, TRUE) = TRUE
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

COMMENT ON FUNCTION public.book_appointment_by_slug(TEXT, UUID, TEXT, TEXT, TIMESTAMPTZ, TEXT, TEXT, UUID)
  IS 'Public booking write path. Validates slug, active service, tenant-owned optional staff ID and bounded input; atomically prevents overlapping bookings and writes client + appointment.';

NOTIFY pgrst, 'reload schema';
