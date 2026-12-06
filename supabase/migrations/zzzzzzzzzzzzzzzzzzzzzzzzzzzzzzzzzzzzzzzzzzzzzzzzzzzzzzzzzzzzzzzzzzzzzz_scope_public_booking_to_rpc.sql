-- Public booking hardening: move all public reads behind narrow SECURITY DEFINER RPCs.
-- The public page needs a business name, active services and busy time windows;
-- it does not need direct access to tenant tables or client/appointment rows.

CREATE OR REPLACE FUNCTION public.get_public_booking_page(p_business_slug text)
RETURNS TABLE (slug text, business_name text, services jsonb)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT b.slug, b.name AS business_name,
    COALESCE(jsonb_agg(jsonb_build_object(
      'id', s.id, 'name', s.name, 'description', s.description,
      'duration_minutes', s.duration_minutes, 'price', s.price, 'color', s.color
    ) ORDER BY s.name) FILTER (WHERE s.id IS NOT NULL), '[]'::jsonb)
  FROM public.businesses b
  LEFT JOIN public.services s ON s.business_id = b.id AND s.is_active IS TRUE
  WHERE p_business_slug IS NOT NULL AND b.slug = p_business_slug
  GROUP BY b.slug, b.name;
$$;

COMMENT ON FUNCTION public.get_public_booking_page(text) IS
  'Public booking read model. Exposes only a business display name and active service fields for the exact requested slug; never exposes tenant table access.';

CREATE OR REPLACE FUNCTION public.get_public_booking_availability(
  p_business_slug text, p_service_id uuid,
  p_window_start timestamptz, p_window_end timestamptz,
  p_staff_id uuid DEFAULT NULL
)
RETURNS TABLE (start_time timestamptz, end_time timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE v_business_id uuid;
BEGIN
  IF p_window_start IS NULL OR p_window_end IS NULL
     OR p_window_end <= p_window_start
     OR p_window_end - p_window_start > interval '26 hours' THEN
    RAISE EXCEPTION 'invalid availability window' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id FROM public.businesses b WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.services s
    WHERE s.id = p_service_id AND s.business_id = v_business_id AND s.is_active IS TRUE
  ) THEN
    RAISE EXCEPTION 'booking service not found' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.id = p_staff_id AND s.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'booking provider not found' USING ERRCODE = '22023';
  END IF;

  -- Return busy intervals only: no customer identity, notes, booking refs or IDs.
  RETURN QUERY
  SELECT a.start_time, a.end_time
  FROM public.appointments a
  WHERE a.business_id = v_business_id
    AND a.status IN ('confirmed', 'pending')
    AND a.start_time < p_window_end AND a.end_time > p_window_start
    AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
  ORDER BY a.start_time;
END;
$$;

COMMENT ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) IS
  'Public booking availability projection. Returns busy time intervals only for one active service and a bounded one-day window; no customer or appointment identifiers.';

-- Strengthen the canonical write RPC. The advisory transaction lock serializes
-- booking attempts per business so simultaneous requests cannot claim one slot.
CREATE OR REPLACE FUNCTION public.book_appointment_by_slug(
  p_business_slug TEXT, p_service_id UUID, p_name TEXT, p_email TEXT,
  p_start_time TIMESTAMPTZ, p_phone TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL, p_staff_id UUID DEFAULT NULL
)
RETURNS TABLE (booking_reference TEXT, appointment_id UUID)
LANGUAGE plpgsql SECURITY DEFINER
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
  IF p_name IS NULL OR btrim(p_name) = '' OR length(btrim(p_name)) > 160
     OR p_email IS NULL OR length(btrim(p_email)) > 254
     OR btrim(p_email) !~* '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     OR length(coalesce(p_phone, '')) > 40
     OR length(coalesce(p_notes, '')) > 1000
     OR p_start_time IS NULL OR p_start_time < now()
     OR p_start_time > now() + interval '180 days' THEN
    RAISE EXCEPTION 'booking details are invalid' USING ERRCODE = '22023';
  END IF;

  SELECT b.id INTO v_business_id FROM public.businesses b WHERE b.slug = p_business_slug;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'booking page not found' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

  SELECT s.duration_minutes INTO v_duration
  FROM public.services s
  WHERE s.id = p_service_id AND s.business_id = v_business_id AND s.is_active = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'service not available' USING ERRCODE = '22023';
  END IF;

  IF p_staff_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.id = p_staff_id AND s.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'booking provider not found' USING ERRCODE = '22023';
  END IF;

  v_end := p_start_time + make_interval(mins => COALESCE(v_duration, 60));
  IF EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.business_id = v_business_id
      AND a.status IN ('confirmed', 'pending')
      AND (p_staff_id IS NULL OR a.staff_id IS NULL OR a.staff_id = p_staff_id)
      AND a.start_time < v_end AND a.end_time > p_start_time
  ) THEN
    RAISE EXCEPTION 'that time slot has just been taken' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.clients (business_id, business_name, email, phone)
  VALUES (v_business_id, btrim(p_name), lower(btrim(p_email)), nullif(btrim(coalesce(p_phone, '')), ''))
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
    p_start_time, v_end, 'confirmed', nullif(btrim(coalesce(p_notes, '')), ''), v_ref
  )
  RETURNING id INTO v_appointment_id;

  booking_reference := v_ref;
  appointment_id := v_appointment_id;
  RETURN NEXT;
END;
$$;

DROP POLICY IF EXISTS "clients_public_update" ON public.clients;
DROP POLICY IF EXISTS "clients_public_insert" ON public.clients;
DROP POLICY IF EXISTS "appointments_public_select_by_ref" ON public.appointments;
DROP POLICY IF EXISTS "appointments_public_insert" ON public.appointments;

-- Active service visibility is tenant-scoped for authenticated staff only.
DROP POLICY IF EXISTS services_business_select ON public.services;
CREATE POLICY services_business_select ON public.services
  FOR SELECT TO authenticated
  USING (business_id = (SELECT business_id FROM public.get_current_staff()));

REVOKE SELECT ON TABLE public.appointments FROM anon;
REVOKE INSERT ON TABLE public.appointments FROM anon;
REVOKE UPDATE ON TABLE public.appointments FROM anon;
REVOKE DELETE ON TABLE public.appointments FROM anon;
REVOKE SELECT ON TABLE public.businesses FROM anon;
REVOKE INSERT ON TABLE public.businesses FROM anon;
REVOKE UPDATE ON TABLE public.businesses FROM anon;
REVOKE DELETE ON TABLE public.businesses FROM anon;
REVOKE SELECT ON TABLE public.clients FROM anon;
REVOKE INSERT ON TABLE public.clients FROM anon;
REVOKE UPDATE ON TABLE public.clients FROM anon;
REVOKE DELETE ON TABLE public.clients FROM anon;
REVOKE SELECT ON TABLE public.services FROM anon;
REVOKE INSERT ON TABLE public.services FROM anon;
REVOKE UPDATE ON TABLE public.services FROM anon;
REVOKE DELETE ON TABLE public.services FROM anon;
REVOKE SELECT ON TABLE public.staff FROM anon;
REVOKE INSERT ON TABLE public.staff FROM anon;
REVOKE UPDATE ON TABLE public.staff FROM anon;
REVOKE DELETE ON TABLE public.staff FROM anon;

REVOKE ALL ON FUNCTION public.get_public_booking_page(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_booking_page(text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_public_booking_availability(text, uuid, timestamptz, timestamptz, uuid) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid) TO anon, authenticated;


-- Invitation bearer tokens must never be readable through the business-wide
-- invites table policy. Keep list metadata and one-time link retrieval behind
-- explicit owner/admin/manager RPC authorization.
DROP POLICY IF EXISTS "Invites viewable by token or business" ON public.invites;
DROP POLICY IF EXISTS "Owners/managers manage invites" ON public.invites;
REVOKE ALL ON TABLE public.invites FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.list_pending_invites(p_business_id uuid)
RETURNS TABLE (id uuid, email text, role text, expires_at timestamptz, created_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.is_active, s.active, true)
  ORDER BY CASE s.role WHEN 'owner' THEN 1 WHEN 'admin' THEN 2 ELSE 3 END
  LIMIT 1;
  IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to view invitations' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT i.id, i.email, i.role, i.expires_at, i.created_at
  FROM public.invites i
  WHERE i.business_id = p_business_id AND i.used IS FALSE
  ORDER BY i.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_invite_join_url(p_invite_id uuid)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_url text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = (SELECT i.business_id FROM public.invites i WHERE i.id = p_invite_id)
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.is_active, s.active, true)
  ORDER BY CASE s.role WHEN 'owner' THEN 1 WHEN 'admin' THEN 2 ELSE 3 END
  LIMIT 1;
  IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to retrieve this invitation link' USING ERRCODE = '42501';
  END IF;
  SELECT '/join/' || i.token INTO v_url
  FROM public.invites i
  WHERE i.id = p_invite_id AND i.business_id = v_actor.business_id
    AND i.used IS FALSE AND (i.expires_at IS NULL OR i.expires_at > now());
  RETURN v_url;
END;
$$;

CREATE OR REPLACE FUNCTION public.queue_invite_email(p_business_id uuid, p_email text)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_invite public.invites%ROWTYPE;
  v_business_name text;
  v_inviter_name text;
  v_existing_id uuid;
  v_event_id uuid;
  v_subject text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.is_active, s.active, true)
  ORDER BY CASE s.role WHEN 'owner' THEN 1 WHEN 'admin' THEN 2 ELSE 3 END
  LIMIT 1;
  IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to send invitations' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_invite FROM public.invites i
  WHERE i.business_id = p_business_id
    AND i.email = lower(btrim(p_email))
    AND i.used IS FALSE
    AND (i.expires_at IS NULL OR i.expires_at > now())
  ORDER BY i.created_at DESC LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No active invitation exists for this email' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_invite.id::text, 1));

  SELECT e.id INTO v_existing_id FROM public.email_events e
  WHERE e.business_id = p_business_id
    AND e.template = 'invite'
    AND e.payload->>'invite_id' = v_invite.id::text
    AND e.status IN ('queued', 'processing', 'sent', 'delivered', 'opened')
  ORDER BY e.created_at DESC LIMIT 1;
  IF v_existing_id IS NOT NULL THEN
    RETURN v_existing_id;
  END IF;

  SELECT b.name INTO v_business_name FROM public.businesses b WHERE b.id = p_business_id;
  SELECT s.name INTO v_inviter_name FROM public.staff s WHERE s.id = v_invite.created_by;
  SELECT t.subject INTO v_subject
  FROM public.transactional_email_templates t
  WHERE t.key = 'invite' AND t.active IS TRUE;
  IF v_subject IS NULL THEN
    RAISE EXCEPTION 'Invitation email template is unavailable' USING ERRCODE = '55000';
  END IF;

  INSERT INTO public.email_events (
    business_id, user_id, template, recipient, subject, payload, status
  ) VALUES (
    p_business_id, auth.uid(), 'invite', v_invite.email, v_subject,
    jsonb_build_object(
      'invite_id', v_invite.id,
      'business_name', COALESCE(v_business_name, 'your team'),
      'inviter_name', COALESCE(v_inviter_name, 'Your teammate'),
      'app_url', 'https://app.avenize.com'
    ),
    'queued'
  ) RETURNING id INTO v_event_id;
  RETURN v_event_id;
END;
$$;

REVOKE ALL ON FUNCTION public.list_pending_invites(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_invite_join_url(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.queue_invite_email(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_pending_invites(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_invite_join_url(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.queue_invite_email(uuid, text) TO authenticated;

NOTIFY pgrst, 'reload schema';
