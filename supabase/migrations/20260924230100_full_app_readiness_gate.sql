CREATE OR REPLACE FUNCTION public.verify_full_app_readiness()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_latest_run uuid;
  v_journey_total int := 0;
  v_journey_pass int := 0;
  v_policyless int := 0;
  v_duplicate_indexes int := 0;
  v_sellable_plans int := 0;
  v_expected_plans int := 5;
  v_subscription_trigger boolean := false;
  v_payment_transition_trigger boolean := false;
  v_webhook_unique boolean := false;
BEGIN
  SELECT run_id INTO v_latest_run
  FROM public.business_os_journey_verifications
  ORDER BY verified_at DESC NULLS LAST LIMIT 1;

  IF v_latest_run IS NOT NULL THEN
    SELECT count(*), count(*) FILTER (WHERE status='pass')
    INTO v_journey_total,v_journey_pass
    FROM public.business_os_journey_verifications WHERE run_id=v_latest_run;
  END IF;

  SELECT count(*) INTO v_policyless
  FROM pg_tables t
  WHERE t.schemaname='public' AND t.rowsecurity
    AND NOT EXISTS (SELECT 1 FROM pg_policies p WHERE p.schemaname='public' AND p.tablename=t.tablename);

  SELECT count(*) INTO v_duplicate_indexes
  FROM (
    SELECT schemaname,tablename,indexdef FROM pg_indexes
    WHERE schemaname='public' GROUP BY schemaname,tablename,indexdef HAVING count(*) > 1
  ) d;

  SELECT count(*) INTO v_sellable_plans
  FROM public.pricing_tiers
  WHERE is_sellable
    AND usd_founding_monthly_cents IS NOT NULL
    AND usd_founding_yearly_cents IS NOT NULL
    AND usd_future_monthly_cents IS NOT NULL
    AND usd_future_yearly_cents IS NOT NULL
    AND plan_code IN ('starter','team','business','pro','scale');

  SELECT EXISTS (
    SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
    WHERE c.relname='business_subscriptions' AND t.tgname='sync_entitlement_from_subscription' AND NOT t.tgisinternal
  ) INTO v_subscription_trigger;

  SELECT EXISTS (
    SELECT 1 FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
    WHERE c.relname='payment_transactions' AND t.tgname='payment_transactions_transition' AND NOT t.tgisinternal
  ) INTO v_payment_transition_trigger;

  SELECT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.payment_webhook_events'::regclass
      AND contype='u'
      AND pg_get_constraintdef(oid) ILIKE '%provider%event_id%'
  ) INTO v_webhook_unique;

  RETURN jsonb_build_object(
    'journey_verification',jsonb_build_object('run_id',v_latest_run,'passed',v_journey_total>0 AND v_journey_total=v_journey_pass,'total',v_journey_total,'passed_count',v_journey_pass),
    'security_boundaries',jsonb_build_object('policyless_rls_tables',v_policyless,'duplicate_indexes',v_duplicate_indexes,'passed',v_policyless=0 AND v_duplicate_indexes=0),
    'payment_gate',jsonb_build_object('sellable_usd_plans',v_sellable_plans,'expected_plans',v_expected_plans,'subscription_entitlement_trigger',v_subscription_trigger,'payment_transition_trigger',v_payment_transition_trigger,'webhook_idempotency_unique_key',v_webhook_unique,'passed',v_sellable_plans=v_expected_plans AND v_subscription_trigger AND v_payment_transition_trigger AND v_webhook_unique)
  );
END;
$$;
REVOKE ALL ON FUNCTION public.verify_full_app_readiness() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.verify_full_app_readiness() TO service_role;
