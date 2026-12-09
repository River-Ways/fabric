-- =============================================================================
-- RUNTIME TENANT-AUTHORIZATION CLOSURE (Increment 2)
-- =============================================================================
-- Found by RUNTIME triage (scripts/security/runtime_tenant_triage.sql) on a
-- fresh PostgreSQL 15 with the full migration chain applied. These functions
-- were executable by `anon` (via the PUBLIC grant `=X/postgres`) and by any
-- `authenticated` user, with NO tenant check. Proven cross-tenant at runtime:
--
--   * get_active_time_entry(p_staff_id)   read tenant B's confidential time entry
--   * update_account_balances(entry_id)   INSERT into tenant B's account_balances
--   * send_email_notification(notif_id)   flip tenant B's notification email flag
--   * advance_incident(incident_id,stage) change tenant B's incident status
--   * send_notification(user_id,...)      inject a notification into user B's inbox
--   * advance_migration(job_id,stage)     change another tenant's migration job
--   * trigger_escalation(...)             write into a foreign escalation path
--   * check_api_key_usage(key_id)         mutate/observe an arbitrary API key
--
-- Two dispositions, chosen per function:
--   GUARD  — it has a legitimate client/edge caller, so it keeps EXECUTE but
--            now derives the owning business and calls assert_business_access
--            (which raises 42501 for a non-member and errors for anon).
--   REVOKE — it is internal (trigger helper / edge-fn service call) with no
--            client caller, so it is revoked from PUBLIC/anon/authenticated and
--            left to service_role.
--
-- assert_business_access is SECURITY INVOKER and calls is_business_member,
-- which treats a no-JWT server session (service_role, cron, triggers) as
-- authorized-by-design but denies anon (anon cannot execute
-- get_current_accessible_businesses, so the call fails closed). Verified at
-- runtime: anon is denied, a member passes, a non-member is denied.
--
-- Idempotent (CREATE OR REPLACE + guarded REVOKE). Sorts last so nothing
-- re-grants these afterwards.
-- =============================================================================

-- ---- GUARD: get_active_time_entry(p_staff_id) --------------------------------
-- The no-arg overload (caller's own active entry) is correct and untouched.
CREATE OR REPLACE FUNCTION public.get_active_time_entry(p_staff_id uuid)
 RETURNS TABLE(id uuid, description text, start_time timestamp with time zone, task_id uuid, project_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_biz uuid;
BEGIN
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.id = p_staff_id;
  PERFORM public.assert_business_access(v_biz);
  RETURN QUERY
  SELECT te.id, te.description, te.start_time, te.task_id, te.project_id
  FROM public.time_entries te
  WHERE te.staff_id = p_staff_id
    AND te.end_time IS NULL
  ORDER BY te.start_time DESC
  LIMIT 1;
END;
$function$;

-- ---- GUARD: advance_incident(p_incident_id, p_stage) ------------------------
CREATE OR REPLACE FUNCTION public.advance_incident(p_incident_id uuid, p_stage text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_biz uuid;
BEGIN
  SELECT i.business_id INTO v_biz FROM public.incidents i WHERE i.id = p_incident_id;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.incidents SET status = p_stage,
    classified_at = CASE WHEN p_stage='classified' THEN NOW() ELSE classified_at END,
    contained_at = CASE WHEN p_stage='contained' THEN NOW() ELSE contained_at END,
    escalated_at = CASE WHEN p_stage='escalated' THEN NOW() ELSE escalated_at END,
    recovered_at = CASE WHEN p_stage='recovered' THEN NOW() ELSE recovered_at END,
    verified_at = CASE WHEN p_stage='verified' THEN NOW() ELSE verified_at END,
    reported_at = CASE WHEN p_stage='reported' THEN NOW() ELSE reported_at END
  WHERE id = p_incident_id;
END;
$function$;

-- ---- GUARD: advance_migration(p_job_id, p_stage) ----------------------------
CREATE OR REPLACE FUNCTION public.advance_migration(p_job_id uuid, p_stage text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_biz uuid;
BEGIN
  SELECT m.business_id INTO v_biz FROM public.migration_jobs m WHERE m.id = p_job_id;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.migration_jobs SET stage = p_stage, updated_at = NOW()
  WHERE id = p_job_id;
END;
$function$;

-- ---- GUARD: send_notification(...) ------------------------------------------
-- A member may notify users in their own business; the owning business is
-- derived from the target user's staff row. When the target has no staff row
-- (system notifications) only a service session can reach this — anon is
-- revoked below.
CREATE OR REPLACE FUNCTION public.send_notification(p_user_id uuid, p_type text, p_title text, p_body text DEFAULT NULL::text, p_data jsonb DEFAULT '{}'::jsonb, p_priority text DEFAULT 'normal'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_notification_id UUID;
  v_biz UUID;
BEGIN
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.user_id = p_user_id LIMIT 1;
  IF v_biz IS NOT NULL THEN
    PERFORM public.assert_business_access(v_biz);
  END IF;
  INSERT INTO public.notifications (id, user_id, type, title, body, data, priority)
  VALUES (gen_random_uuid(), p_user_id, p_type, p_title, p_body, p_data, p_priority)
  RETURNING id INTO v_notification_id;
  RETURN v_notification_id;
END;
$function$;

-- ---- GUARD: get_campaign_stats() — cross-tenant aggregate leak --------------
-- The original counted ALL sent email_campaigns with no business filter;
-- SECURITY DEFINER bypasses RLS, so any authenticated user saw every tenant's
-- campaign totals. Scope to the caller's own business.
CREATE OR REPLACE FUNCTION public.get_campaign_stats()
RETURNS TABLE(total_campaigns bigint, total_sent bigint, avg_open_rate numeric, avg_click_rate numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $function$
DECLARE v_business_id uuid;
BEGIN
  SELECT r.business_id INTO v_business_id FROM public.resolve_current_user_context() r LIMIT 1;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'No active business membership' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT
    COUNT(*)::bigint,
    COALESCE(SUM(sent_count), 0)::bigint,
    CASE WHEN SUM(sent_count) > 0 THEN ROUND(AVG(opened_count * 100.0 / NULLIF(sent_count, 0)), 2) ELSE 0 END,
    CASE WHEN SUM(sent_count) > 0 THEN ROUND(AVG(clicked_count * 100.0 / NULLIF(sent_count, 0)), 2) ELSE 0 END
  FROM public.email_campaigns WHERE status = 'sent' AND business_id = v_business_id;
END;
$function$;

-- ---- GUARD: get_ticket_stats() — cross-tenant aggregate leak ----------------
CREATE OR REPLACE FUNCTION public.get_ticket_stats()
RETURNS TABLE(open_count bigint, in_progress_count bigint, resolved_count bigint, urgent_count bigint, avg_response_time interval)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $function$
DECLARE
  v_business_id uuid;
  v_open BIGINT; v_in_progress BIGINT; v_resolved BIGINT; v_urgent BIGINT; v_avg INTERVAL;
BEGIN
  SELECT r.business_id INTO v_business_id FROM public.resolve_current_user_context() r LIMIT 1;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'No active business membership' USING ERRCODE='42501';
  END IF;
  SELECT COUNT(*) INTO v_open         FROM public.tickets WHERE status = 'open' AND business_id = v_business_id;
  SELECT COUNT(*) INTO v_in_progress  FROM public.tickets WHERE status = 'in_progress' AND business_id = v_business_id;
  SELECT COUNT(*) INTO v_resolved     FROM public.tickets WHERE status IN ('resolved','closed') AND business_id = v_business_id;
  SELECT COUNT(*) INTO v_urgent       FROM public.tickets WHERE priority = 'urgent' AND status NOT IN ('resolved','closed') AND business_id = v_business_id;
  SELECT AVG(first_response_at - created_at) INTO v_avg FROM public.tickets WHERE first_response_at IS NOT NULL AND business_id = v_business_id;
  RETURN QUERY SELECT v_open, v_in_progress, v_resolved, v_urgent, v_avg;
END;
$function$;

-- ---- REVOKE: legacy / test-only overloads found by the text-arg sweep -------
-- bootstrap_business(text,text,text,text) is the LEGACY unguarded overload: it
-- has no auth.uid() check and does `INSERT INTO auth.users (email,
-- encrypted_password, ...)` from caller-supplied values. Verified at runtime:
-- anon created a business + auth user + staff row. The hardened overload
-- bootstrap_business(text,text,uuid) keeps its auth.uid() guard and stays
-- available to authenticated; the legacy one is revoked everywhere.
-- seed_golden_dataset / cleanup_golden_datasets are test fixtures with no
-- client caller; they delete + recreate businesses and auth users.
DO $revoke_legacy$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND (
        (p.proname = 'bootstrap_business'
         AND pg_get_function_identity_arguments(p.oid)
             = 'p_business_name text, p_owner_name text, p_email text, p_password_hash text')
        OR p.proname IN ('seed_golden_dataset','cleanup_golden_datasets')
      )
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', r.sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
    EXCEPTION WHEN undefined_object THEN NULL;
    END;
  END LOOP;
END;
$revoke_legacy$;

-- bootstrap_business(text,text,uuid) is guarded but must not be anon-reachable.
DO $revoke_bb_anon$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'bootstrap_business'
      AND pg_get_function_identity_arguments(p.oid)
          = 'p_business_name text, p_staff_full_name text, p_user_id uuid'
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', r.sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
    EXCEPTION WHEN undefined_object THEN NULL;
    END;
  END LOOP;
END;
$revoke_bb_anon$;

-- ---- REVOKE: internal-only functions ----------------------------------------
-- update_account_balances  — called by the journal-posting trigger (010).
-- send_email_notification  — edge/cron notification dispatch.
-- trigger_escalation       — internal escalation engine.
-- check_api_key_usage      — api-gateway service path.
-- provision_sso_user / update_sso_session — SSO provisioning/session engine.
-- record_check / record_heartbeat         — monitor/cron ingestion.
-- record_outcome                          — recommendation outcome loop (service).
-- generate_reporting_update               — reporting generator (cron).
-- None have a client caller; service_role retains EXECUTE.
DO $revoke$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname IN (
      'update_account_balances','send_email_notification',
      'trigger_escalation','check_api_key_usage',
      'provision_sso_user','update_sso_session',
      'record_check','record_heartbeat','record_outcome',
      'generate_reporting_update',
      'mark_automation_run_success','mark_automation_run_failed',
      'increment_automation_stats','advance_action_step',
      'page_platform_oncall','run_workflows_for_business_event',
      'handler_operational_intelligence_event',
      -- OTP/SMS status writers found by the text-arg sweep: anon-executable, no
      -- guard, no client or edge caller (no SMS edge function exists). They
      -- UPDATE otp_requests / sms_messages by id and would otherwise let anon
      -- mark an OTP verified.
      'record_otp_verification','update_sms_status',
      -- Cron / event-bus / internal engine entry points: no client caller, only
      -- pg_cron and edge functions (which use service_role) invoke them. Any
      -- authenticated user could otherwise trigger a cross-business sweep.
      'emit_staff_joined','emit_due_operational_events',
      'execute_due_automations','process_due_business_workflows',
      'retry_failed_workflows','run_scheduled_workflows',
      'scan_all_business_exceptions','run_platform_health_check',
      'handle_new_business_defaults','assert_posted_journal_entry_balanced',
      'cleanup_expired_rate_limits',
      -- Edge-internal helpers: their only callers are edge functions using the
      -- service-role key (verified per function), so `authenticated` is revoked
      -- too. Secret-comparison and pricing helpers must never be browser-callable.
      'check_edge_rate_limit','record_integration_check',
      'claim_account_deletion_requests','finalize_account_deletion',
      'paystack_reconcile_cron_authorized','plan_price_usd_cents',
      'verify_webhook_dispatch_secret',
      -- _core derives its actor from the workflow's own business with no
      -- caller-membership check; its migration revoked it but a later blanket
      -- re-grant (zzzzzzzzzz_reconcile_998_blanket_function_grant.sql) restored
      -- `authenticated`. The membership-checked wrapper execute_business_workflow
      -- is the client entry point and is untouched.
      'execute_business_workflow_core',
      -- Internal integrity metadata probe has no application caller; it must
      -- remain service_role-only rather than exposing schema inventory to clients.
      'integrity_dependency_exists'
    )
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', r.sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
    EXCEPTION WHEN undefined_object THEN NULL;
    END;
  END LOOP;
END;
$revoke$;

-- ---- REVOKE anon from the guarded functions ---------------------------------
-- They remain callable by authenticated members (guarded above) and service_role.
-- update_user_engagement carries its own auth.uid() self-guard, so it only
-- needs anon removed (a real session is required to reach it).
DO $revoke_anon$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname IN (
      'get_active_time_entry','advance_incident','advance_migration',
      'send_notification','update_user_engagement'
    )
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', r.sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
    EXCEPTION WHEN undefined_object THEN NULL;
    END;
  END LOOP;
END;
$revoke_anon$;
