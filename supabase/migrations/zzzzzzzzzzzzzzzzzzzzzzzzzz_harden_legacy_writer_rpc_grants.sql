-- Final legacy RPC hardening. The 26-character z-prefix sorts after the
-- repository's existing 25-character closure migrations, including the final
-- blanket/table grant and RPC-overload closures.
-- Final legacy RPC hardening. This intentionally uses a longer z-prefix
-- than the tenant RPC closure and export-authority migrations so it sorts
-- after the blanket function-grant migration and all earlier grant repairs.
-- Harden legacy SECURITY DEFINER writer RPCs and close portal invitation expiry.
--
-- The time-off and incident RPCs have no tenant/role authorization in their
-- original definitions and are not referenced by the current product client.
-- Keep them available to trusted server-side callers only.
REVOKE EXECUTE ON FUNCTION public.approve_time_off(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(uuid)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.acknowledge_incident(uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.acknowledge_incident(uuid, text)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.resolve_incident(uuid, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_incident(uuid, text, text)
  TO service_role;

COMMENT ON FUNCTION public.approve_time_off(uuid) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized leave approval flow.';
COMMENT ON FUNCTION public.acknowledge_incident(uuid, text) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized incident workflow.';
COMMENT ON FUNCTION public.resolve_incident(uuid, text, text) IS
  'Internal-only legacy RPC. Browser execution revoked; use tenant-authorized incident workflow.';

-- Portal invitation acceptance is intentionally available before login, but
-- its bearer token must be the generated 64-character token and must not be
-- expired. The previous definition checked only token + pending status.
CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token TEXT)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_invitation_id UUID;
BEGIN
  IF p_token IS NULL OR char_length(p_token) <> 64 THEN
    RETURN NULL;
  END IF;

  UPDATE public.portal_invitations
  SET
    status = 'accepted',
    accepted_at = now()
  WHERE token = p_token
    AND status = 'pending'
    AND expires_at > now()
  RETURNING id INTO v_invitation_id;

  RETURN v_invitation_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.accept_portal_invitation(text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_portal_invitation(text)
  TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.accept_portal_invitation(text) IS
  'Pre-auth portal bearer-token flow. Requires a 64-character token for a pending, unexpired invitation.';


-- ---------------------------------------------------------------------------
-- Close remaining browser RPC grants and enforce the intended caller boundary.
-- ---------------------------------------------------------------------------

-- Internal utilities called only by Edge Functions / database triggers / cron.
REVOKE EXECUTE ON FUNCTION public.check_edge_rate_limit(text, text, integer, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_edge_rate_limit(text, text, integer, integer)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.record_integration_check(text, text, text, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_integration_check(text, text, text, integer)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.handler_operational_intelligence_event(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.handler_operational_intelligence_event(uuid)
  TO service_role;

-- The scheduler is invoked by pg_cron as postgres; browser roles must never
-- be able to trigger a global scheduled-workflow sweep.
REVOKE EXECUTE ON FUNCTION public.process_due_business_workflows()
  FROM PUBLIC, anon, authenticated;

-- The old generator is unused by the current API Keys page (which writes
-- through owner-scoped RLS). Keep it server-only rather than leaving a
-- SECURITY DEFINER key-issuance bypass.
REVOKE EXECUTE ON FUNCTION public.generate_api_key(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.generate_api_key(text)
  TO service_role;

-- Account deletion finalization is an Edge Function operation. In a
-- SECURITY DEFINER function current_user is the function owner, not the
-- caller; validate the JWT role instead.
CREATE OR REPLACE FUNCTION public.finalize_account_deletion(
  p_request_id UUID,
  p_success BOOLEAN,
  p_note TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.account_deletion_requests
  SET
    status = CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
    processed_at = CASE WHEN p_success THEN now() ELSE NULL END,
    resolution_note = COALESCE(
      p_note,
      CASE
        WHEN p_success THEN 'Personal account authentication record deleted by privacy processor.'
        ELSE 'Privacy processor could not complete account deletion; request returned to the queue.'
      END
    )
  WHERE id = p_request_id
    AND status = 'in_review';
END;
$$;

REVOKE EXECUTE ON FUNCTION public.finalize_account_deletion(uuid, boolean, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(uuid, boolean, text)
  TO service_role;

-- Client activity telemetry is allowed for signed-in users, but business
-- context must belong to the caller. Service-role Edge Functions may emit
-- platform-level events without a user session.
CREATE OR REPLACE FUNCTION public.emit_platform_activity(
  p_event_type TEXT,
  p_feature TEXT DEFAULT NULL,
  p_business_id UUID DEFAULT NULL,
  p_result TEXT DEFAULT NULL,
  p_severity TEXT DEFAULT 'info',
  p_service TEXT DEFAULT 'web-app',
  p_correlation_id TEXT DEFAULT NULL,
  p_payload JSONB DEFAULT '{}'::jsonb
)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_id BIGINT;
  v_actor UUID := auth.uid();
  v_email TEXT;
  v_biz_name TEXT;
  v_role TEXT := auth.role();
BEGIN
  IF nullif(btrim(p_event_type), '') IS NULL OR length(p_event_type) > 120 THEN
    RETURN NULL;
  END IF;

  IF octet_length(coalesce(p_payload, '{}'::jsonb)::text) > 16384 THEN
    RAISE EXCEPTION 'Activity payload exceeds 16 KB';
  END IF;

  IF v_role IS DISTINCT FROM 'service_role' THEN
    IF v_actor IS NULL THEN
      RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_business_id IS NOT NULL AND NOT EXISTS (
      SELECT 1
      FROM public.get_current_staff() cs
      WHERE cs.business_id = p_business_id
    ) THEN
      RAISE EXCEPTION 'Not authorized for business activity context' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_severity NOT IN ('info', 'warn', 'error', 'critical') THEN
    p_severity := 'info';
  END IF;

  IF v_actor IS NOT NULL THEN
    SELECT email INTO v_email FROM auth.users WHERE id = v_actor;
  END IF;

  IF p_business_id IS NOT NULL THEN
    SELECT name INTO v_biz_name FROM public.businesses WHERE id = p_business_id;
  END IF;

  INSERT INTO public.platform_activity_events
    (event_type, actor_id, actor_email, business_id, business_name, feature,
     result, severity, service, correlation_id, payload)
  VALUES
    (p_event_type, v_actor, v_email, p_business_id, v_biz_name, p_feature,
     coalesce(p_result, 'completed'), p_severity, p_service, p_correlation_id,
     public.sanitize_platform_payload(coalesce(p_payload, '{}'::jsonb)))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.emit_platform_activity(text, text, uuid, text, text, text, text, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.emit_platform_activity(text, text, uuid, text, text, text, text, jsonb)
  TO authenticated, service_role;

-- Restrict own-account and tenant-scoped RPCs to signed-in users only.
REVOKE EXECUTE ON FUNCTION public.cancel_account_deletion()
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_account_deletion()
  TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.revoke_my_passkey(text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revoke_my_passkey(text)
  TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.mark_chat_conversation_read(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_chat_conversation_read(uuid)
  TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Meeting guest tokens: short-lived, host-issued, and unusable after a meeting
-- has ended. Existing tokens are backfilled before the constraint is enforced.
-- ---------------------------------------------------------------------------
ALTER TABLE public.meeting_participants
  ADD COLUMN IF NOT EXISTS guest_token_expires_at TIMESTAMPTZ;

UPDATE public.meeting_participants p
SET guest_token_expires_at = COALESCE(
  m.scheduled_end + interval '24 hours',
  m.scheduled_start + interval '24 hours',
  p.created_at + interval '30 days',
  now() + interval '30 days'
)
FROM public.meetings m
WHERE p.meeting_id = m.id
  AND p.guest_token IS NOT NULL
  AND p.guest_token_expires_at IS NULL;

ALTER TABLE public.meeting_participants
  DROP CONSTRAINT IF EXISTS meeting_guest_token_expiry_required;

ALTER TABLE public.meeting_participants
  ADD CONSTRAINT meeting_guest_token_expiry_required
  CHECK (guest_token IS NULL OR guest_token_expires_at IS NOT NULL)
  NOT VALID;

ALTER TABLE public.meeting_participants
  VALIDATE CONSTRAINT meeting_guest_token_expiry_required;

CREATE OR REPLACE FUNCTION public.generate_meeting_token(
  p_meeting_id UUID,
  p_guest_email TEXT DEFAULT NULL,
  p_guest_name TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_scheduled_start TIMESTAMPTZ;
  v_scheduled_end TIMESTAMPTZ;
  v_token TEXT;
  v_name TEXT;
  v_expires_at TIMESTAMPTZ;
BEGIN
  SELECT m.business_id, m.scheduled_start, m.scheduled_end
    INTO v_business_id, v_scheduled_start, v_scheduled_end
  FROM public.meetings m
  WHERE m.id = p_meeting_id
    AND m.status IN ('scheduled', 'live');

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found or no longer accepting guests';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id
      AND mp.staff_id = v_staff_id
      AND mp.role IN ('host', 'co_host')
      AND mp.status IN ('invited', 'joined')
  ) THEN
    RAISE EXCEPTION 'Only the meeting host or co-host may invite guests' USING ERRCODE = '42501';
  END IF;

  v_name := coalesce(nullif(btrim(p_guest_name), ''), nullif(btrim(p_guest_email), ''));
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Guest name or email is required';
  END IF;

  v_token := encode(gen_random_bytes(24), 'hex');
  v_expires_at := coalesce(
    v_scheduled_end + interval '24 hours',
    v_scheduled_start + interval '24 hours',
    now() + interval '30 days'
  );

  INSERT INTO public.meeting_participants (
    meeting_id, guest_name, guest_email, guest_token, guest_token_expires_at,
    role, status
  ) VALUES (
    p_meeting_id, v_name, p_guest_email, v_token, v_expires_at, 'guest', 'invited'
  );

  INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type)
  SELECT p_meeting_id, id, 'invited'
  FROM public.meeting_participants
  WHERE meeting_id = p_meeting_id
    AND guest_token = v_token;

  RETURN v_token;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.generate_meeting_token(uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_meeting_token(uuid, text, text)
  TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.send_meeting_chat_guest(
  p_meeting_id UUID,
  p_guest_token TEXT,
  p_body TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_meeting_status TEXT;
  v_guest_name TEXT;
  v_id UUID;
BEGIN
  IF p_guest_token IS NULL OR length(btrim(p_guest_token)) < 32 THEN
    RAISE EXCEPTION 'Invalid or expired guest token' USING ERRCODE = '42501';
  END IF;

  IF p_body IS NULL OR length(btrim(p_body)) = 0 OR length(p_body) > 4000 THEN
    RAISE EXCEPTION 'Message body must contain 1–4000 characters';
  END IF;

  SELECT m.business_id, m.status
    INTO v_business_id, v_meeting_status
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL OR v_meeting_status NOT IN ('scheduled', 'live') THEN
    RAISE EXCEPTION 'Meeting is not accepting guest messages';
  END IF;

  SELECT p.guest_name INTO v_guest_name
  FROM public.meeting_participants p
  WHERE p.meeting_id = p_meeting_id
    AND p.guest_token = p_guest_token
    AND p.status IN ('invited', 'joined', 'left')
    AND p.guest_token_expires_at > now()
  LIMIT 1;

  IF v_guest_name IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired guest token' USING ERRCODE = '42501';
  END IF;

  PERFORM set_config('meeting.guest_token', p_guest_token, true);

  INSERT INTO public.meeting_chat_messages
    (meeting_id, business_id, guest_token, guest_name, body)
  VALUES
    (p_meeting_id, v_business_id, p_guest_token, v_guest_name, btrim(p_body))
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.send_meeting_chat_guest(uuid, text, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_meeting_chat_guest(uuid, text, text)
  TO authenticated, service_role;

-- Quote tokens are one-shot decisions. A bearer token cannot reverse a
-- previously accepted/rejected quote.
CREATE OR REPLACE FUNCTION public.respond_to_quote(p_token TEXT, p_action TEXT)
RETURNS public.quotes
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_quote public.quotes%ROWTYPE;
BEGIN
  IF p_action NOT IN ('accepted', 'rejected') THEN
    RAISE EXCEPTION 'invalid action';
  END IF;

  SELECT * INTO v_quote
  FROM public.quotes
  WHERE access_token = p_token
    AND (expires_at IS NULL OR expires_at > now())
  FOR UPDATE;

  IF v_quote.id IS NULL THEN
    RAISE EXCEPTION 'quote not found or expired';
  END IF;

  -- Idempotent retry of the same decision is safe; reversal is not.
  IF v_quote.status IN ('accepted', 'rejected') THEN
    IF v_quote.status = p_action THEN
      RETURN v_quote;
    END IF;
    RAISE EXCEPTION 'quote is already finalized';
  END IF;

  UPDATE public.quotes
  SET status = p_action, updated_at = now()
  WHERE id = v_quote.id
    AND status NOT IN ('accepted', 'rejected', 'expired', 'converted')
  RETURNING * INTO v_quote;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'quote is already finalized';
  END IF;

  RETURN v_quote;
END;
$$

-- Public API-key verification remains an intentional bearer-key entry point.
-- It validates a hashed high-entropy key, status, expiry and optional IP
-- allowlist; do not remove its pre-auth grant.
REVOKE EXECUTE ON FUNCTION public.verify_api_key(text, inet)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_api_key(text, inet)
  TO anon, authenticated, service_role;


-- Keep public API-key verification as an intentional bearer-key entry point,
-- but pin its SECURITY DEFINER search_path and schema-qualify the protected
-- table. Invalid keys return no rows (no validity oracle).
CREATE OR REPLACE FUNCTION public.verify_api_key(
  p_raw_key TEXT,
  p_ip INET DEFAULT NULL
)
RETURNS TABLE (
  api_key_id UUID,
  business_id UUID,
  scopes TEXT[],
  permissions JSONB
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_hash TEXT;
  v_row RECORD;
BEGIN
  IF p_raw_key IS NULL OR p_raw_key = '' THEN
    RETURN;
  END IF;

  v_hash := encode(digest(p_raw_key, 'sha256'), 'hex');

  SELECT id, business_id, scopes, permissions, allowed_ips,
         expires_at, is_active, needs_rotation
  INTO v_row
  FROM public.api_keys
  WHERE key_hash = v_hash
  LIMIT 1;

  IF NOT FOUND
     OR v_row.is_active IS DISTINCT FROM TRUE
     OR v_row.needs_rotation IS TRUE
     OR (v_row.expires_at IS NOT NULL AND v_row.expires_at < now()) THEN
    RETURN;
  END IF;

  IF v_row.allowed_ips IS NOT NULL
     AND cardinality(v_row.allowed_ips) > 0
     AND (p_ip IS NULL OR NOT (p_ip = ANY(v_row.allowed_ips))) THEN
    RETURN;
  END IF;

  UPDATE public.api_keys
  SET use_count = use_count + 1, last_used_at = now()
  WHERE id = v_row.id;

  RETURN QUERY
  SELECT v_row.id, v_row.business_id, v_row.scopes, v_row.permissions;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.verify_api_key(text, inet) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_api_key(text, inet)
  TO anon, authenticated, service_role;
