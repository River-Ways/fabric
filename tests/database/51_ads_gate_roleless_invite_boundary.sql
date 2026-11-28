-- Ads Gate regression: invite overloads, invite-token RLS, roleless claims.
BEGIN;

DO $server_side$
BEGIN
  IF public.jwt_is_server_side_session() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'server-side session without JWT claims must remain authorized';
  END IF;
  IF public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'no-JWT server-side membership path regressed';
  END IF;
END
$server_side$;

DO $legacy_rpc$
BEGIN
  IF to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy caller-controlled five-argument accept_invite still exists';
  END IF;
  IF to_regprocedure('public.accept_invite(text,text,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy three-argument accept_invite still exists';
  END IF;
  IF has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute canonical accept_invite';
  END IF;
  IF to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL
     AND (has_function_privilege('anon', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')
       OR has_function_privilege('authenticated', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'legacy caller-controlled bootstrap_business remains client-executable';
  END IF;
  IF to_regprocedure('public.bootstrap_business(text,text,uuid)') IS NOT NULL
     AND has_function_privilege('anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute current bootstrap_business';
  END IF;
END
$legacy_rpc$;

DO $invite_policy$
DECLARE
  v_qual text;
BEGIN
  SELECT qual INTO v_qual
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'invites'
    AND policyname = 'invites_select_tenant_scoped';

  IF v_qual IS NULL THEN
    RAISE EXCEPTION 'tenant-scoped invite SELECT policy is missing';
  END IF;
  IF v_qual ILIKE '%OR TRUE%' THEN
    RAISE EXCEPTION 'invite SELECT policy contains a tautological OR TRUE';
  END IF;
  IF NOT (SELECT 'authenticated' = ANY(roles) FROM pg_policies
          WHERE schemaname = 'public' AND tablename = 'invites'
            AND policyname = 'invites_select_tenant_scoped') THEN
    RAISE EXCEPTION 'invite SELECT policy is not authenticated-only';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'invites'
      AND COALESCE(qual, '') ILIKE '%OR TRUE%'
  ) THEN
    RAISE EXCEPTION 'a tautological invite policy remains';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'invites'
      AND cmd = 'ALL'
  ) THEN
    RAISE EXCEPTION 'an ALL invite policy can OR-bypass pending-only SELECT restrictions';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'invites'
      AND policyname = 'Owners/managers delete invites'
      AND cmd = 'DELETE'
  ) THEN
    RAISE EXCEPTION 'manager invite deletion policy is missing or not DELETE-only';
  END IF;
END
$invite_policy$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{}', true);

DO $roleless$
DECLARE
  v_business uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
BEGIN
  IF public.jwt_is_server_side_session() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'roleless claims were misclassified as a server-side session';
  END IF;
  IF public.is_business_member(v_business) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'is_business_member accepted roleless claims';
  END IF;
  IF public.has_business_role(v_business, ARRAY['owner','admin']) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'has_business_role accepted roleless claims';
  END IF;
  BEGIN
    PERFORM public.ads_gate_require_business(v_business);
    RAISE EXCEPTION 'ads_gate_require_business accepted roleless claims';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$roleless$;

-- These three SECURITY DEFINER writers must use the same claim-class guard;
-- source-level contract complements the roleless predicate behavior above.
DO $inline_guard_contract$
DECLARE
  v_name text;
  v_source text;
  v_names text[] := ARRAY[
    'create_portal_session',
    'set_reporting_manager',
    'save_meeting_decisions'
  ];
BEGIN
  FOREACH v_name IN ARRAY v_names LOOP
    SELECT p.prosrc INTO v_source
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = v_name
    ORDER BY p.oid DESC
    LIMIT 1;

    IF v_source IS NULL OR v_source NOT ILIKE '%jwt_is_server_side_session%' THEN
      RAISE EXCEPTION '% does not use the shared fail-closed session classifier', v_name;
    END IF;
  END LOOP;
END
$inline_guard_contract$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000000099","role":"authenticated"}',
  true
);

DO $foreign_user$
DECLARE
  v_business uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
BEGIN
  IF public.is_business_member(v_business) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'non-member authenticated subject was authorized for foreign business';
  END IF;
  IF public.has_business_role(v_business, ARRAY['owner','admin']) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'non-member authenticated subject received a business role';
  END IF;
  BEGIN
    PERFORM public.ads_gate_require_business(v_business);
    RAISE EXCEPTION 'ads_gate_require_business accepted a foreign authenticated user';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$foreign_user$;

-- F7: prevent cross-tenant active-role writes and direct account-balance RPCs.
DO $f7_contract$
DECLARE
  v_source text;
BEGIN
  SELECT p.prosrc INTO v_source
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'clear_active_role'
  LIMIT 1;

  IF v_source IS NULL
     OR v_source NOT ILIKE '%v_caller.business_id = v_staff.business_id%'
     OR v_source NOT ILIKE '%v_caller.role IN%' THEN
    RAISE EXCEPTION 'clear_active_role lacks same-business owner/admin authorization';
  END IF;

  IF has_function_privilege('anon', 'public.clear_active_role(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute clear_active_role';
  END IF;
  IF has_function_privilege('anon', 'public.set_active_role(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute set_active_role';
  END IF;
  IF has_function_privilege('anon', 'public.create_portal_session(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute create_portal_session';
  END IF;
  IF has_function_privilege('anon', 'public.set_reporting_manager(uuid,uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute set_reporting_manager';
  END IF;
  IF has_function_privilege('anon', 'public.save_meeting_decisions(uuid,jsonb,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute save_meeting_decisions';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.save_meeting_decisions(uuid,jsonb,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated lost save_meeting_decisions product access';
  END IF;
  IF has_function_privilege('authenticated', 'public.update_account_balances(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can directly execute update_account_balances';
  END IF;
  IF has_function_privilege('anon', 'public.update_account_balances(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can directly execute update_account_balances';
  END IF;
END
$f7_contract$;

-- The repository's writer RPC inventory includes legacy functions that were
-- SECURITY DEFINER and inherited PUBLIC execution. Assert that none of the
-- identified writer signatures remain callable by anon after the final grant
-- reconciliation. Missing historical overloads are intentionally skipped.
DO $writer_grant_contract$
DECLARE
  v_sig text;
  v_signatures text[] := ARRAY[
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
    'public.approve_time_off(uuid)',
    'public.bootstrap_business(text,text,text,text)',
    'public.bootstrap_business(text,text,uuid)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_signatures LOOP
    IF to_regprocedure(v_sig) IS NOT NULL
       AND has_function_privilege('anon', v_sig, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon retains EXECUTE on privileged writer %', v_sig;
    END IF;
  END LOOP;
  IF to_regprocedure('public.bootstrap_business(text,text,uuid)') IS NOT NULL
     AND NOT has_function_privilege('authenticated', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated lost the current bootstrap_business product path';
  END IF;
  IF to_regprocedure('public.seed_golden_dataset(text)') IS NOT NULL
     AND has_function_privilege('authenticated', 'public.seed_golden_dataset(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can execute test-only seed_golden_dataset';
  END IF;
END
$writer_grant_contract$;

DO $writer_role_matrix$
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
  v_authenticated_contract text[] := ARRAY[
    'public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)',
    'public.advance_incident(uuid,text)',
    'public.advance_migration(uuid,text)',
    'public.submit_requisition(uuid)',
    'public.resubmit_requisition(uuid,jsonb)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_service_only LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      IF has_function_privilege('authenticated', v_sig, 'EXECUTE') THEN
        RAISE EXCEPTION 'authenticated retains execute on service-only writer %', v_sig;
      END IF;
      IF NOT has_function_privilege('service_role', v_sig, 'EXECUTE') THEN
        RAISE EXCEPTION 'service_role lost execute on internal writer %', v_sig;
      END IF;
    END IF;
  END LOOP;

  FOREACH v_sig IN ARRAY v_authenticated_contract LOOP
    IF to_regprocedure(v_sig) IS NOT NULL
       AND NOT has_function_privilege('authenticated', v_sig, 'EXECUTE') THEN
      RAISE EXCEPTION 'authenticated lost required product RPC %', v_sig;
    END IF;
  END LOOP;
END
$writer_role_matrix$;

-- Client-facing writers must reject a foreign business through the shared
-- guard; internal-only monitoring/notification writers are service-role only.
DO $tenant_writer_contract$
DECLARE
  v_source text;
BEGIN
  SELECT p.prosrc INTO v_source
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'advance_incident'
  ORDER BY p.oid DESC LIMIT 1;
  IF v_source IS NULL OR v_source NOT ILIKE '%ads_gate_require_business%' THEN
    RAISE EXCEPTION 'advance_incident lacks tenant authorization';
  END IF;

  SELECT p.prosrc INTO v_source
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'advance_migration'
  ORDER BY p.oid DESC LIMIT 1;
  IF v_source IS NULL OR v_source NOT ILIKE '%ads_gate_require_business%' THEN
    RAISE EXCEPTION 'advance_migration lacks tenant authorization';
  END IF;

  SELECT p.prosrc INTO v_source
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'submit_requisition'
  ORDER BY p.oid DESC LIMIT 1;
  IF v_source IS NULL OR v_source NOT ILIKE '%ads_gate_require_business%' THEN
    RAISE EXCEPTION 'submit_requisition lacks tenant authorization';
  END IF;

  SELECT p.prosrc INTO v_source
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'resubmit_requisition'
  ORDER BY p.oid DESC LIMIT 1;
  IF v_source IS NULL OR v_source NOT ILIKE '%ads_gate_require_business%' THEN
    RAISE EXCEPTION 'resubmit_requisition lacks tenant authorization';
  END IF;

  IF to_regprocedure('public.approve_time_off(uuid)') IS NOT NULL THEN
    SELECT p.prosrc INTO v_source FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'approve_time_off'
    ORDER BY p.oid DESC LIMIT 1;
    IF v_source IS NULL OR v_source NOT ILIKE '%has_business_role%' THEN
      RAISE EXCEPTION 'approve_time_off lacks manager authorization';
    END IF;
  END IF;

  IF has_function_privilege('authenticated', 'public.update_user_engagement(uuid,text,text,text,integer)', 'EXECUTE')
     AND NOT EXISTS (
       SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public' AND p.proname = 'update_user_engagement'
         AND p.prosrc ILIKE '%auth.uid() IS DISTINCT FROM p_user_id%'
     ) THEN
    RAISE EXCEPTION 'update_user_engagement lacks user self-authorization';
  END IF;
END
$tenant_writer_contract$;



-- F11: the later 998 blanket grant must not restore browser execution to
-- internal-only trigger/job helpers. Check every existing overload by name.
DO $internal_rpc_grant_contract$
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
      IF has_function_privilege('authenticated', v_oid, 'EXECUTE')
         OR has_function_privilege('anon', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'browser role retains EXECUTE on internal helper %', v_oid::regprocedure;
      END IF;
      IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'service_role lost EXECUTE on internal helper %', v_oid::regprocedure;
      END IF;
    END LOOP;
  END LOOP;
END
$internal_rpc_grant_contract$;

ROLLBACK;
