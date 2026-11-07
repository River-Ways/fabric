CREATE OR REPLACE FUNCTION public.register_for_event(
  p_event_id uuid,
  p_email text,
  p_full_name text,
  p_phone text DEFAULT NULL::text,
  p_company text DEFAULT NULL::text,
  p_custom_answers jsonb DEFAULT '{}'::jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_reg_id uuid;
  v_event public.events%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_available integer;
  v_email text;
  v_full_name text;
  v_rate_allowed boolean;
  v_answers jsonb := COALESCE(p_custom_answers, '{}'::jsonb);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  v_rate_allowed := public.check_edge_rate_limit(
    'event-registration-user:' || auth.uid()::text,
    'event_registration', 5, 600
  );
  IF v_rate_allowed IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Too many event registration attempts' USING ERRCODE = 'P0001';
  END IF;

  v_email := lower(btrim(COALESCE(v_staff.email, '')));
  v_full_name := COALESCE(
    NULLIF(btrim(v_staff.full_name), ''),
    NULLIF(btrim(v_staff.name), '')
  );

  IF p_event_id IS NULL
     OR v_email = ''
     OR length(v_email) > 254
     OR position('@' in v_email) < 2
     OR v_full_name IS NULL
     OR length(v_full_name) > 120
     OR (p_phone IS NOT NULL AND length(p_phone) > 40)
     OR (p_company IS NOT NULL AND length(p_company) > 120)
     OR jsonb_typeof(v_answers) <> 'object'
     OR octet_length(v_answers::text) > 16384 THEN
    RAISE EXCEPTION 'Registration details are invalid' USING ERRCODE = '22023';
  END IF;

  -- The browser-supplied identity must match the signed-in staff record.
  IF lower(btrim(COALESCE(p_email, ''))) IS DISTINCT FROM v_email THEN
    RAISE EXCEPTION 'Registration email does not match the signed-in user' USING ERRCODE = '42501';
  END IF;

  -- Lock the tenant-scoped event row so capacity and duplicate checks are atomic.
  SELECT * INTO v_event
  FROM public.events
  WHERE id = p_event_id
    AND business_id = v_staff.business_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Event not found' USING ERRCODE = 'P0002';
  END IF;

  IF COALESCE(v_event.is_cancelled, false) THEN
    RAISE EXCEPTION 'Event is cancelled' USING ERRCODE = '22023';
  END IF;
  IF NOT COALESCE(v_event.is_published, false) THEN
    RAISE EXCEPTION 'Event is not open for registration' USING ERRCODE = '22023';
  END IF;
  IF NOT COALESCE(v_event.requires_registration, true) THEN
    RAISE EXCEPTION 'Registration is not enabled for this event' USING ERRCODE = '22023';
  END IF;
  IF v_event.registration_deadline IS NOT NULL
     AND v_event.registration_deadline <= now() THEN
    RAISE EXCEPTION 'Registration deadline has passed' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.event_registrations er
    WHERE er.event_id = p_event_id
      AND (er.user_id = v_staff.id OR lower(er.email) = v_email)
  ) THEN
    RAISE EXCEPTION 'Already registered for this event' USING ERRCODE = '23505';
  END IF;

  IF v_event.max_capacity IS NOT NULL THEN
    v_available := v_event.max_capacity - COALESCE(v_event.current_registrations, 0);
    IF v_available <= 0 THEN
      IF NOT COALESCE(v_event.allow_waitlist, false) THEN
        RAISE EXCEPTION 'Event is full' USING ERRCODE = '22023';
      END IF;

      IF EXISTS (
        SELECT 1 FROM public.event_waitlist ew
        WHERE ew.event_id = p_event_id
          AND lower(ew.email) = v_email
          AND COALESCE(ew.status, 'waiting') NOT IN ('cancelled', 'removed')
      ) THEN
        RAISE EXCEPTION 'Already on the event waitlist' USING ERRCODE = '23505';
      END IF;

      INSERT INTO public.event_waitlist (event_id, email, full_name, position)
      VALUES (p_event_id, v_email, v_full_name, COALESCE(v_event.waitlist_count, 0) + 1);

      UPDATE public.events
      SET waitlist_count = COALESCE(waitlist_count, 0) + 1
      WHERE id = p_event_id;

      RETURN NULL;
    END IF;
  END IF;

  INSERT INTO public.event_registrations (
    event_id, email, full_name, phone, company, user_id, custom_answers, registration_source
  ) VALUES (
    p_event_id, v_email, v_full_name, p_phone, p_company,
    v_staff.id, v_answers, 'website'
  )
  RETURNING id INTO v_reg_id;

  UPDATE public.events
  SET current_registrations = COALESCE(current_registrations, 0) + 1
  WHERE id = p_event_id;

  RETURN v_reg_id;
END;
$function$;
