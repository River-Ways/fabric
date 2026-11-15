-- =============================================================================
-- FINAL SECURITY CONTRACT CLOSURE
-- Restores invitation authorization and removes PostgREST argument-name
-- ambiguity from the legacy enum analytics overload without breaking its
-- positional SQL compatibility contract.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.create_invite(
  p_email text,
  p_role text DEFAULT 'staff',
  p_member_kind text DEFAULT 'staff',
  p_business_id uuid DEFAULT NULL,
  p_expires_days integer DEFAULT 7
)
RETURNS TABLE(
  p_token text,
  p_join_url text,
  p_business_name text,
  p_seat_available boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $invite$
DECLARE
  v_business_id uuid;
  v_inviter public.staff%ROWTYPE;
  v_seat_ok boolean;
  v_token text;
  v_role text := lower(btrim(p_role));
  v_kind text := lower(btrim(p_member_kind));
  v_days integer;
BEGIN
  SELECT *
    INTO v_inviter
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active business members can send invites.'
      USING ERRCODE = '42501';
  END IF;

  v_business_id := COALESCE(p_business_id, v_inviter.business_id);

  IF v_inviter.business_id IS DISTINCT FROM v_business_id
     OR v_inviter.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.'
      USING ERRCODE = '42501';
  END IF;

  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required'
      USING ERRCODE = '23502';
  END IF;

  IF v_role NOT IN ('admin', 'manager', 'team_lead', 'staff') THEN
    RAISE EXCEPTION 'Invalid role. Allowed: admin, manager, team_lead, staff.'
      USING ERRCODE = '23514';
  END IF;

  IF v_kind NOT IN ('staff', 'consultant', 'vendor', 'expert', 'partner') THEN
    RAISE EXCEPTION 'Invalid member kind. Allowed: staff, consultant, vendor, expert, partner.'
      USING ERRCODE = '23514';
  END IF;

  IF v_inviter.role = 'manager' AND v_role IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Managers cannot grant elevated administrative roles.'
      USING ERRCODE = '42501';
  END IF;

  IF v_inviter.role = 'admin' AND v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner role cannot be granted by invite.'
      USING ERRCODE = '42501';
  END IF;

  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);

  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::text, NULL::text, NULL::text, false;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.invites
    WHERE business_id = v_business_id
      AND email = lower(btrim(p_email))
      AND used = false
      AND (expires_at IS NULL OR expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.'
      USING ERRCODE = '23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.invites (
    business_id, email, role, member_kind, token, created_by, expires_at
  ) VALUES (
    v_business_id,
    lower(btrim(p_email)),
    v_role,
    v_kind,
    v_token,
    v_inviter.id,
    now() + (v_days || ' days')::interval
  );

  RETURN QUERY
  SELECT
    v_token,
    '/join/' || v_token,
    (SELECT name FROM public.businesses WHERE id = v_business_id),
    true;
END
$invite$;

-- CREATE OR REPLACE preserves the ACL established by the hardened migration.
-- Keep the enum overload for positional SQL callers, but rename its category
-- argument so named PostgREST calls using p_category resolve only to the
-- canonical text overload below.
DROP FUNCTION public.record_analytics_event(
  uuid, uuid, text, public.event_category, text, text, text, jsonb, integer, text
);

CREATE FUNCTION public.record_analytics_event(
  p_business_id uuid,
  p_user_id uuid,
  p_event_name text,
  p_legacy_category public.event_category,
  p_page text DEFAULT NULL,
  p_component text DEFAULT NULL,
  p_action text DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb,
  p_duration_ms integer DEFAULT NULL,
  p_session_id text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $analytics_enum$
DECLARE
  v_event_id uuid;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
  ) THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.analytics_events (
    business_id, user_id, event_name, category,
    page, component, action, metadata, duration_ms, session_id
  ) VALUES (
    p_business_id, p_user_id, p_event_name, p_legacy_category::text,
    p_page, p_component, p_action, p_metadata, p_duration_ms, p_session_id
  )
  RETURNING id INTO v_event_id;

  RETURN v_event_id;
END
$analytics_enum$;

-- This overload is a compatibility implementation for internal positional
-- calls. It is not an API surface; the SECURITY DEFINER wrapper remains the
-- supported authenticated route for legacy engagement events.
REVOKE ALL ON FUNCTION public.record_analytics_event(
  uuid, uuid, text, public.event_category, text, text, text, jsonb, integer, text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_analytics_event(
  uuid, uuid, text, public.event_category, text, text, text, jsonb, integer, text
) TO service_role;

-- The text overload is the sole named-argument API contract used by the app.
REVOKE ALL ON FUNCTION public.record_analytics_event(
  uuid, uuid, text, text, text, text, text, jsonb, integer, text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_analytics_event(
  uuid, uuid, text, text, text, text, text, jsonb, integer, text
) TO authenticated, service_role;
