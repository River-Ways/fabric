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
-- Recreate this policy safely on a second migration pass. Without this DROP,
-- the earlier SELECT policy is removed and the duplicate CREATE aborts before
-- invites_select_tenant_scoped is restored.
DROP POLICY IF EXISTS "Owners/managers delete invites" ON public.invites;

-- Keep the broad manager policy out of SELECT: permissive policies are
-- OR-combined, so an ALL policy would bypass the pending-only read predicate.
-- Invite creation/acceptance is handled by SECURITY DEFINER RPCs.
CREATE POLICY "Owners/managers delete invites"
  ON public.invites
  FOR DELETE
  TO authenticated
  USING (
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
  -- The four-argument legacy overload is obsolete and service-only.
  -- Preserve the authenticated three-argument compatibility path above.
  FOREACH v_sig IN ARRAY ARRAY[
    'public.bootstrap_business(text,text,text,text)'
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


-- F9/F10: reusable tenant gate for SECURITY DEFINER business writers.
CREATE OR REPLACE FUNCTION public.ads_gate_require_business(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized: no business context' USING ERRCODE = '42501';
  END IF;

  IF NOT public.jwt_is_server_side_session()
     AND NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Not authorized for this business' USING ERRCODE = '42501';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.ads_gate_require_business(uuid) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.ads_gate_require_business(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.advance_incident(p_incident_id uuid, p_stage text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.incidents WHERE id = p_incident_id;
  IF v_business_id IS NULL THEN RETURN; END IF;
  PERFORM public.ads_gate_require_business(v_business_id);

  UPDATE public.incidents SET status = p_stage,
    classified_at = CASE WHEN p_stage = 'classified' THEN NOW() ELSE classified_at END,
    contained_at = CASE WHEN p_stage = 'contained' THEN NOW() ELSE contained_at END,
    escalated_at = CASE WHEN p_stage = 'escalated' THEN NOW() ELSE escalated_at END,
    recovered_at = CASE WHEN p_stage = 'recovered' THEN NOW() ELSE recovered_at END,
    verified_at = CASE WHEN p_stage = 'verified' THEN NOW() ELSE verified_at END,
    reported_at = CASE WHEN p_stage = 'reported' THEN NOW() ELSE reported_at END
  WHERE id = p_incident_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.advance_migration(p_job_id uuid, p_stage text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM public.migration_jobs WHERE id = p_job_id;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Job not found';
  END IF;
  PERFORM public.ads_gate_require_business(v_business_id);

  UPDATE public.migration_jobs SET stage = p_stage, updated_at = NOW()
  WHERE id = p_job_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_requisition(p_requisition_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_req RECORD;
  v_category RECORD;
BEGIN
  SELECT * INTO v_req FROM public.requisitions WHERE id = p_requisition_id;
  IF NOT FOUND THEN RETURN; END IF;
  PERFORM public.ads_gate_require_business(v_req.business_id);

  SELECT * INTO v_category FROM public.requisition_categories WHERE id = v_req.category_id;

  IF v_category.auto_approve_below IS NOT NULL
     AND v_req.amount <= v_category.auto_approve_below
     AND v_category.requires_approval = FALSE THEN
    UPDATE public.requisitions SET status = 'approved', resolved_at = NOW() WHERE id = p_requisition_id;
    INSERT INTO public.approval_workflow_log (requisition_id, action, actor_type, details)
    VALUES (p_requisition_id, 'auto_approved', 'system', '{"reason": "Below auto-approve threshold"}');
    RETURN;
  END IF;

  UPDATE public.requisitions
  SET status = 'pending_approval', submitted_at = NOW(), updated_at = NOW()
  WHERE id = p_requisition_id;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type)
  SELECT p_requisition_id, 'submitted', id, 'staff' FROM public.staff WHERE user_id = auth.uid();

  INSERT INTO public.requisition_follow_ups (
    requisition_id, target_id, target_type, type, subject, message
  )
  SELECT p_requisition_id, s.id, 'approver', 'approval_request',
    'New requisition requires your approval: ' || v_req.title,
    'A requisition has been submitted and requires your approval.'
  FROM public.staff s
  WHERE s.business_id = v_req.business_id AND s.role IN ('manager', 'owner');
END;
$function$;

CREATE OR REPLACE FUNCTION public.resubmit_requisition(
  p_requisition_id uuid,
  p_changes jsonb DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_req RECORD;
BEGIN
  SELECT * INTO v_req FROM public.requisitions WHERE id = p_requisition_id;
  IF NOT FOUND THEN RETURN; END IF;
  PERFORM public.ads_gate_require_business(v_req.business_id);

  IF v_req.status IS DISTINCT FROM 'denied' THEN
    RAISE EXCEPTION 'Can only resubmit denied requisitions';
  END IF;

  IF p_changes IS NOT NULL THEN
    UPDATE public.requisitions
    SET title = COALESCE(p_changes->>'title', title),
        description = COALESCE(p_changes->>'description', description),
        amount = COALESCE((p_changes->>'amount')::numeric, amount),
        items = COALESCE(p_changes->'items', items),
        reason = COALESCE(p_changes->>'reason', reason),
        status = 'pending_approval',
        denial_reason = NULL, denial_notes = NULL, denied_by = NULL, denied_at = NULL,
        submitted_at = NOW(), updated_at = NOW()
    WHERE id = p_requisition_id;
  ELSE
    UPDATE public.requisitions
    SET status = 'pending_approval',
        denial_reason = NULL, denial_notes = NULL, denied_by = NULL, denied_at = NULL,
        submitted_at = NOW(), updated_at = NOW()
    WHERE id = p_requisition_id;
  END IF;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type)
  SELECT p_requisition_id, 'resubmitted', id, 'staff' FROM public.staff WHERE user_id = auth.uid();
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_time_off(p_request_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id
  FROM public.time_off_requests
  WHERE id = p_request_id;

  IF v_business_id IS NULL THEN RETURN; END IF;

  IF NOT public.jwt_is_server_side_session()
     AND NOT public.has_business_role(v_business_id, ARRAY['owner', 'admin', 'manager']) THEN
    RAISE EXCEPTION 'Not authorized to approve time off' USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'approved',
      approved_by = (SELECT id FROM public.staff WHERE user_id = auth.uid()),
      approved_at = NOW()
  WHERE id = p_request_id;
END;
$function$;

-- Engagement events are user-scoped, not business-scoped. A browser caller
-- may only update its own auth user; server-side telemetry keeps its contract.
CREATE OR REPLACE FUNCTION public.update_user_engagement(
  p_user_id uuid,
  p_session_id text,
  p_event_type text,
  p_feature_name text DEFAULT NULL,
  p_duration_seconds integer DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_engagement RECORD;
  v_today DATE := CURRENT_DATE;
BEGIN
  IF NOT public.jwt_is_server_side_session() AND auth.uid() IS DISTINCT FROM p_user_id THEN
    RAISE EXCEPTION 'Not authorized to update another user engagement record' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_engagement FROM public.user_engagement
  WHERE user_id = p_user_id AND session_id = p_session_id;

  IF NOT FOUND THEN
    INSERT INTO public.user_engagement (user_id, session_id, session_start, last_active_date)
    VALUES (p_user_id, p_session_id, NOW(), v_today)
    ON CONFLICT (user_id) WHERE session_id = p_session_id DO UPDATE SET
      session_start = NOW(), last_active_date = v_today;

    SELECT * INTO v_engagement FROM public.user_engagement WHERE user_id = p_user_id;
  END IF;

  CASE p_event_type
    WHEN 'session_end' THEN
      UPDATE public.user_engagement SET
        session_end = NOW(),
        session_duration_seconds = EXTRACT(EPOCH FROM (NOW() - session_start))::INTEGER,
        updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
      PERFORM public.update_user_streak(p_user_id);
      PERFORM public.update_daily_activity(p_user_id, v_today);
    WHEN 'page_view' THEN
      UPDATE public.user_engagement SET pages_visited = pages_visited + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'action' THEN
      UPDATE public.user_engagement SET actions_performed = actions_performed + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'feature_used' THEN
      UPDATE public.user_engagement SET
        features_used = array_append(features_used, p_feature_name),
        actions_performed = actions_performed + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'search' THEN
      UPDATE public.user_engagement SET searches_made = searches_made + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
  END CASE;
END;
$function$;

-- Internal monitoring, OTP, notification and API-key writers have no direct
-- browser RPC caller. Keep their service-role contract and remove client access.
DO $ads_gate_internal_writers$
DECLARE
  v_sig text;
  v_service_only text[] := ARRAY[
    'public.seed_golden_dataset(text)',
    'public.send_notification(uuid,text,text,text,jsonb,text)',
    'public.create_notification(uuid,uuid,text,text,notification_category,notification_channel,text,uuid,jsonb,text,text,timestamptz)',
    'public.record_otp_verification(text,boolean)',
    'public.record_check(uuid,text,integer,integer,text,text)',
    'public.notify_critical_recommendation()',
    'public.acknowledge_incident(uuid,text)',
    'public.resolve_incident(uuid,text,text)',
    'public.record_heartbeat(uuid)',
    'public.send_email_notification(uuid)',
    'public.check_api_key_usage(uuid)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_service_only LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC, authenticated', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_sig);
    END IF;
  END LOOP;
END
$ads_gate_internal_writers$;


-- F11: 998_create_all_missing_tables.sql grants EXECUTE on every public
-- function to authenticated after the earlier hardening migration has revoked
-- these internal helpers. Reapply the reviewed internal-only boundary after
-- that blanket grant. The RPC manifest marks these helpers as not frontend-
-- referenced; audit-internal-rpc-exposure.mjs guards that contract.
DO $ads_gate_internal_rpc_reconciliation$
DECLARE
  v_name text;
  v_oid oid;
  v_internal_names text[] := ARRAY[
    'advance_action_step',
    'apply_goods_receipt',
    'audit_procurement_event',
    'audit_property_commission',
    'audit_row_change',
    'audit_signature_event',
    'award_xp',
    'cancel_registration',
    'check_achievements',
    'check_in_attendee',
    'cleanup_expired_rate_limits',
    'cleanup_golden_datasets',
    'deny_time_off',
    'detect_contracts_expiring',
    'detect_contracts_expiring_all',
    'detect_customer_inactive_all',
    'detect_payroll_due',
    'detect_payroll_due_all',
    'emit_campaign_converted',
    'emit_deal_lost',
    'emit_deal_won',
    'emit_inventory_low',
    'emit_invoice_overdue',
    'emit_payment_received',
    'emit_project_delayed',
    'emit_staff_event',
    'emit_staff_joined',
    'emit_task_completed',
    'enforce_approval_on_status_change',
    'execute_automation_action',
    'execute_due_automations',
    'handler_derive_relationships',
    'handler_propagate_capture',
    'handler_update_entity_freshness',
    'increment_automation_stats',
    'maintain_task_actual_hours',
    'mark_automation_run_failed',
    'mark_automation_run_success',
    'notify_email_channel'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_internal_names LOOP
    FOR v_oid IN
      SELECT p.oid
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' AND p.proname = v_name
    LOOP
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC, authenticated', v_oid::regprocedure);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_oid::regprocedure);
    END LOOP;
  END LOOP;
END
$ads_gate_internal_rpc_reconciliation$;
