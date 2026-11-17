-- Ads Gate: close the legacy invite takeover and roleless-claims authorization boundary.
-- Forward-only closure based on the current main migration chain.
-- This intentionally does not import the older, much broader PR #697 migration.

-- Prevent future functions created by this migration owner in public from
-- inheriting PostgreSQL's default PUBLIC EXECUTE grant. Explicit product
-- grants remain required for client-callable RPCs.
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- F1: the original 5-argument invite RPC can create auth.users and staff rows
-- from caller-supplied identity fields. The product uses only the canonical
-- authenticated accept_invite(text,text) entry point.
DROP FUNCTION IF EXISTS public.accept_invite(text, uuid, text, text, text);
DROP FUNCTION IF EXISTS public.accept_invite(text, text, uuid);

REVOKE ALL ON FUNCTION public.accept_invite(text, text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_invite(text, text) TO authenticated;

-- F2: remove the historical OR TRUE policy. Only owner/admin/manager users
-- may enumerate pending invite tokens inside their own business.
DROP POLICY IF EXISTS "Invites viewable by token or business" ON public.invites;
DROP POLICY IF EXISTS invites_select_tenant_scoped ON public.invites;
DROP POLICY IF EXISTS "Owners/managers manage invites" ON public.invites;

CREATE POLICY "Owners/managers manage invites"
  ON public.invites
  FOR ALL
  TO authenticated
  USING (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY invites_select_tenant_scoped
  ON public.invites
  FOR SELECT
  TO authenticated
  USING (
    used = false
    AND (expires_at IS NULL OR expires_at > now())
    AND business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  );

-- F3/F4: claims that are present but contain neither sub nor a trusted role
-- are malformed client context, not a server-side session. Preserve the
-- intentional no-JWT (trigger/cron/migration) and explicit service-role paths.
CREATE OR REPLACE FUNCTION public.jwt_is_server_side_session()
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT
    (SELECT raw FROM claims) IS NULL
    OR COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated');
$function$;

REVOKE ALL ON FUNCTION public.jwt_is_server_side_session() FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.jwt_is_server_side_session() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT CASE
    WHEN p_business_id IS NULL THEN false
    WHEN (SELECT j->>'sub' FROM claims) IS NOT NULL THEN
      EXISTS (
        SELECT 1
        FROM public.get_current_accessible_businesses() ab
        WHERE ab.business_id = p_business_id
      )
    WHEN (SELECT raw FROM claims) IS NULL THEN true
    WHEN COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated')
      THEN true
    ELSE false
  END;
$function$;

REVOKE ALL ON FUNCTION public.is_business_member(uuid) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_business_member(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT CASE
    WHEN p_business_id IS NULL THEN false
    WHEN (SELECT j->>'sub' FROM claims) IS NOT NULL THEN
      EXISTS (
        SELECT 1
        FROM public.get_current_staff() cs
        WHERE cs.business_id = p_business_id
          AND cs.role = ANY(p_roles)
      )
    WHEN (SELECT raw FROM claims) IS NULL THEN true
    WHEN COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated')
      THEN true
    ELSE false
  END;
$function$;

REVOKE ALL ON FUNCTION public.has_business_role(uuid, text[]) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_business_role(uuid, text[]) TO authenticated, service_role;

-- F6: the obsolete four-argument bootstrap function trusts caller-supplied
-- email/password and has no auth.uid() binding. Keep it server-side only.
DO $do$
BEGIN
  IF to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.bootstrap_business(text,text,text,text) FROM anon, PUBLIC, authenticated;
    GRANT EXECUTE ON FUNCTION public.bootstrap_business(text,text,text,text) TO service_role;
  END IF;

  -- The current three-argument bootstrap path validates auth.uid() internally;
  -- retain its authenticated product contract while removing anonymous access.
  IF to_regprocedure('public.bootstrap_business(text,text,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.bootstrap_business(text,text,uuid) FROM anon, PUBLIC;
    GRANT EXECUTE ON FUNCTION public.bootstrap_business(text,text,uuid) TO authenticated, service_role;
  END IF;
END
$do$;


-- F5: three SECURITY DEFINER writers previously treated any missing JWT sub
-- as a server-side caller. A set-but-roleless claims object therefore skipped
-- the membership check. Use the shared class predicate so malformed client
-- context follows the normal membership/owner-admin path and fails closed.

CREATE OR REPLACE FUNCTION public.create_portal_session(p_invitation_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_token TEXT;
  v_business_id UUID;
  v_status TEXT;
BEGIN
  SELECT business_id, status INTO v_business_id, v_status
  FROM public.portal_invitations
  WHERE id = p_invitation_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Invitation not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_status IS DISTINCT FROM 'pending' AND v_status IS DISTINCT FROM 'accepted' THEN
    RAISE EXCEPTION 'Invitation is not active' USING ERRCODE = '22023';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.portal_sessions (invitation_id, token)
  VALUES (p_invitation_id, v_token);

  RETURN v_token;
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_reporting_manager(
  p_staff_id uuid,
  p_manager_id uuid,
  p_position_title text,
  p_department text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_level INTEGER;
  v_business_id UUID;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Unknown staff member.';
  END IF;

  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = v_business_id
      AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Reporting structure changes require owner/admin in this business.';
    END IF;
  END IF;

  IF p_manager_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = p_manager_id AND s.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;
  END IF;

  IF p_manager_id IS NULL THEN
    v_level := 0;
  ELSE
    SELECT COALESCE(MAX(level), 0) + 1 INTO v_level
    FROM public.reporting_structure
    WHERE staff_id = p_manager_id;
  END IF;

  INSERT INTO public.reporting_structure (business_id, staff_id, manager_id, position_title, department, level)
  VALUES (v_business_id, p_staff_id, p_manager_id, p_position_title, p_department, v_level)
  ON CONFLICT (business_id, staff_id) DO UPDATE SET
    manager_id = p_manager_id,
    position_title = p_position_title,
    department = p_department,
    level = v_level,
    updated_at = NOW();
END;
$function$;

CREATE OR REPLACE FUNCTION public.save_meeting_decisions(
  p_meeting_id uuid,
  p_decisions jsonb DEFAULT NULL,
  p_actions jsonb DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id UUID;
  v_dec_count INT := 0;
  v_act_count INT := 0;
  v_dec JSONB;
  v_act JSONB;
BEGIN
  SELECT business_id INTO v_business_id FROM public.meetings WHERE id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('error', 'Meeting not found');
  END IF;

  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_decisions IS NOT NULL THEN
    FOR v_dec IN SELECT * FROM jsonb_array_elements(p_decisions) LOOP
      INSERT INTO public.meeting_decisions (business_id, meeting_id, decision_text, rationale, timestamp_ms, status)
      VALUES (v_business_id, p_meeting_id,
        v_dec->>'text', v_dec->>'rationale',
        NULLIF((v_dec->>'timestamp_ms')::bigint, NULL),
        COALESCE(v_dec->>'status', 'decided'));
      v_dec_count := v_dec_count + 1;
    END LOOP;
  END IF;

  IF p_actions IS NOT NULL THEN
    FOR v_act IN SELECT * FROM jsonb_array_elements(p_actions) LOOP
      INSERT INTO public.meeting_actions (business_id, meeting_id, action_text, assignee_id, due_date, priority, status, timestamp_ms)
      VALUES (v_business_id, p_meeting_id,
        v_act->>'text',
        NULLIF(v_act->>'assignee_id', '')::uuid,
        NULLIF(v_act->>'due_date', '')::date,
        COALESCE(v_act->>'priority', 'medium'),
        COALESCE(v_act->>'status', 'open'),
        NULLIF(v_act->>'timestamp_ms', '')::bigint);
      v_act_count := v_act_count + 1;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'decisions_saved', v_dec_count,
    'actions_saved', v_act_count
  );
END;
$function$;


-- F7: active-role reset must be tenant-scoped, and balance recomputation is
-- an internal accounting writer rather than a client RPC.
CREATE OR REPLACE FUNCTION public.clear_active_role(p_staff_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_staff RECORD;
  v_caller RECORD;
  v_authorized BOOLEAN := false;
BEGIN
  SELECT * INTO v_staff FROM public.staff WHERE id = p_staff_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT * INTO v_caller FROM public.get_current_staff();
  IF FOUND THEN
    v_authorized := (v_caller.id = p_staff_id)
      OR (
        v_caller.business_id = v_staff.business_id
        AND v_caller.role IN ('owner', 'admin')
      );
  END IF;

  IF NOT v_authorized THEN
    RETURN;
  END IF;

  UPDATE public.staff SET active_role = NULL WHERE id = p_staff_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.clear_active_role(uuid) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.clear_active_role(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_active_role(uuid, text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_active_role(uuid, text) TO authenticated, service_role;

-- create_journal_entry invokes this under its SECURITY DEFINER owner context;
-- no browser or anonymous caller needs direct execution.
REVOKE ALL ON FUNCTION public.update_account_balances(uuid) FROM anon, authenticated, PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_account_balances(uuid) TO service_role;


-- F8: SECURITY DEFINER writer RPCs are authenticated product operations,
-- never anonymous/public entry points. The older save_meeting_decisions
-- migration granted authenticated but left PostgreSQL's default PUBLIC
-- EXECUTE privilege intact.
REVOKE ALL ON FUNCTION public.create_portal_session(uuid) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_portal_session(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_reporting_manager(uuid, uuid, text, text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_reporting_manager(uuid, uuid, text, text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.save_meeting_decisions(uuid, jsonb, jsonb) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.save_meeting_decisions(uuid, jsonb, jsonb) TO authenticated, service_role;


-- F6/F8/F9/F10: remove anonymous/PUBLIC execution from additional
-- SECURITY DEFINER writer RPCs identified by the repository's RPC attack
-- matrix. Preserve the authenticated and service-role contracts unless the
-- function is a test-only bootstrap helper.
DO $ads_gate_writer_grants$
DECLARE
  v_sig text;
  v_authenticated_only text[] := ARRAY[
    'public.seed_golden_dataset(text)',
    'public.provision_sso_user(uuid,text,text,text,jsonb)',
    'public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)',
    'public.send_notification(uuid,text,text,text,jsonb,text)',
    'public.create_notification(uuid,uuid,text,text,notification_category,notification_channel,text,uuid,jsonb,text,text,timestamptz)',
    'public.advance_incident(uuid,text)',
    'public.advance_migration(uuid,text)',
    'public.record_otp_verification(text,boolean)',
    'public.record_check(uuid,text,integer,integer,text,text)',
    'public.notify_critical_recommendation()',
    'public.acknowledge_incident(uuid,text)',
    'public.resolve_incident(uuid,text,text)',
    'public.record_heartbeat(uuid)',
    'public.send_email_notification(uuid)',
    'public.check_api_key_usage(uuid)',
    'public.update_user_engagement(uuid,text,text,text,integer)',
    'public.update_user_engagement(uuid,text,text,integer)',
    'public.submit_requisition(uuid)',
    'public.resubmit_requisition(uuid,jsonb)',
    'public.approve_time_off(uuid)'
  ];
BEGIN
  -- bootstrap_business is a dead duplicate of create_business_and_owner;
  -- no frontend, edge-function, or script caller exists in the repository.
  FOREACH v_sig IN ARRAY ARRAY[
    'public.bootstrap_business(text,text,text,text)',
    'public.bootstrap_business(text,text,uuid)'
  ] LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC, authenticated', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_sig);
    END IF;
  END LOOP;

  FOREACH v_sig IN ARRAY v_authenticated_only LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', v_sig);
    END IF;
  END LOOP;
END
$ads_gate_writer_grants$;
