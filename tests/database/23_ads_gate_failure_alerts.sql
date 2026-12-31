BEGIN;

DO $$
DECLARE
  v_platform_ops REGPROCEDURE := to_regprocedure('public.platform_ops()');
  v_log_error REGPROCEDURE := to_regprocedure('public.log_platform_error(text,text,text,text,uuid,text,uuid)');
  v_record_check REGPROCEDURE := to_regprocedure('public.record_integration_check(text,text,text,integer)');
  v_evaluate REGPROCEDURE := to_regprocedure('public.evaluate_platform_alerts()');
  v_trigger_exists BOOLEAN;
  v_count INTEGER;
  v_ops JSONB;
BEGIN
  IF v_platform_ops IS NULL OR v_log_error IS NULL OR v_record_check IS NULL OR v_evaluate IS NULL THEN
    RAISE EXCEPTION 'FAIL: platform operations alert functions are missing';
  END IF;

  IF NOT has_function_privilege('authenticated', v_platform_ops, 'EXECUTE')
     OR has_function_privilege('anon', v_platform_ops, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: platform_ops RPC must be authenticated-only';
  END IF;
  IF NOT has_function_privilege('authenticated', v_log_error, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_log_error, 'EXECUTE')
     OR has_function_privilege('anon', v_log_error, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: platform error logger grants are incorrect';
  END IF;
  IF NOT has_function_privilege('service_role', v_record_check, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_evaluate, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot run platform health and alert checks';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.platform_incidents', 'SELECT')
     OR has_table_privilege('anon', 'public.platform_incidents', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.platform_error_events', 'SELECT')
     OR has_table_privilege('anon', 'public.platform_error_events', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.platform_integration_status', 'SELECT')
     OR has_table_privilege('anon', 'public.platform_integration_status', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: platform alert table read grants are incorrect';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='platform_incidents'
      AND policyname='platform_incidents_admin_select' AND cmd='SELECT'
      AND roles @> ARRAY['authenticated']::name[] AND qual ILIKE '%is_platform_admin%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='platform_error_events'
      AND policyname='platform_error_events_admin_select' AND cmd='SELECT'
      AND roles @> ARRAY['authenticated']::name[] AND qual ILIKE '%is_platform_admin%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='platform_integration_status'
      AND policyname='platform_integration_status_admin_select' AND cmd='SELECT'
      AND roles @> ARRAY['authenticated']::name[] AND qual ILIKE '%is_platform_admin%'
  ) THEN
    RAISE EXCEPTION 'FAIL: platform alert table RLS is not admin-restricted';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.platform_alert_thresholds WHERE key='signup.failure_count_5m' AND warning_value=1)
     OR NOT EXISTS (SELECT 1 FROM public.platform_alert_thresholds WHERE key='lead.failure_count_15m' AND warning_value=1)
     OR NOT EXISTS (SELECT 1 FROM public.platform_alert_thresholds WHERE key='payment.failure_count_15m' AND warning_value=1) THEN
    RAISE EXCEPTION 'FAIL: signup, lead, or payment alert threshold is missing';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.payment_transactions'::regclass
      AND tgname='trg_payment_failure_platform_alert'
      AND NOT tgisinternal
  ) INTO v_trigger_exists;
  IF NOT v_trigger_exists THEN RAISE EXCEPTION 'FAIL: payment failure alert trigger is missing'; END IF;

  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname='supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='platform_incidents')
       OR NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname='supabase_realtime' AND schemaname='public' AND tablename='platform_error_events') THEN
      RAISE EXCEPTION 'FAIL: platform alert tables are missing from Realtime publication';
    END IF;
  ELSE
    RAISE EXCEPTION 'FAIL: supabase_realtime publication is missing';
  END IF;

  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname='pg_cron') THEN
    IF NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-evaluate-platform-alerts' AND schedule='* * * * *') THEN
      RAISE EXCEPTION 'FAIL: one-minute platform alert evaluator cron is missing';
    END IF;
  END IF;

  INSERT INTO public.platform_error_events (source, source_detail, severity, message, client_event_id)
  VALUES
    ('auth', 'signup_failed', 'error', 'Ads Gate synthetic signup failure', gen_random_uuid()),
    ('edge-function', 'lead_capture_failed', 'error', 'Ads Gate synthetic lead failure', gen_random_uuid()),
    ('webhook', 'payment_failed', 'error', 'Ads Gate synthetic payment failure', gen_random_uuid());

  PERFORM public.evaluate_platform_alerts();

  SELECT COUNT(*) INTO v_count
  FROM public.platform_incidents
  WHERE trigger_key IN ('signup.failure_count_5m','lead.failure_count_15m','payment.failure_count_15m')
    AND status IN ('open','investigating');
  IF v_count < 3 THEN
    RAISE EXCEPTION 'FAIL: not all three failure types created visible platform incidents (found %)', v_count;
  END IF;

  RAISE NOTICE 'PASS: signup, lead, and payment failures create platform incidents; Ops access and realtime are admin-restricted';
END;
$$;

-- Verify the Ops RPC and direct incident reads deny a non-admin user.
DO $$
DECLARE
  v_id UUID;
BEGIN
  INSERT INTO public.platform_incidents (trigger_key, severity, title, summary, affected_business_count, status)
  VALUES ('ads_gate.non_admin_probe', 'warning', 'Ads Gate RLS Probe', 'Synthetic test row', 0, 'open')
  RETURNING id INTO v_id;
  PERFORM set_config('ads_gate.incident_id', v_id::TEXT, TRUE);
END;
$$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000000', TRUE);

DO $$
DECLARE
  v_id UUID := current_setting('ads_gate.incident_id')::UUID;
  v_count INTEGER;
  v_ops JSONB;
BEGIN
  SELECT COUNT(*) INTO v_count FROM public.platform_incidents WHERE id = v_id;
  IF v_count <> 0 THEN RAISE EXCEPTION 'FAIL: non-admin can read platform incidents'; END IF;

  v_ops := public.platform_ops();
  IF v_ops->>'authorized' IS DISTINCT FROM 'false' THEN
    RAISE EXCEPTION 'FAIL: platform_ops RPC did not deny non-admin caller';
  END IF;
  RAISE NOTICE 'PASS: non-admin cannot read incidents or platform operations data';
END;
$$;

ROLLBACK;
