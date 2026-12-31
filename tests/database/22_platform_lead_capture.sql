DO $$
DECLARE
  limiter REGPROCEDURE := to_regprocedure('public.consume_platform_event_rate_limit(text)');
  v_seed TEXT := 'ci-platform-lead-' || gen_random_uuid()::TEXT;
  v_key TEXT := md5(v_seed) || md5('platform-lead:' || v_seed);
  r RECORD;
  i INTEGER;
BEGIN
  IF limiter IS NULL THEN RAISE EXCEPTION 'FAIL: platform lead rate limiter missing'; END IF;

  IF has_function_privilege('anon', limiter, 'EXECUTE')
     OR has_function_privilege('authenticated', limiter, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: browser role can call platform lead limiter directly';
  END IF;
  IF NOT has_function_privilege('service_role', limiter, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot call platform lead limiter';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leads'
      AND policyname = 'leads_platform_admin_select'
      AND cmd = 'SELECT'
      AND roles @> ARRAY['authenticated']::name[]
      AND qual ILIKE '%business_id IS NULL%'
      AND qual ILIKE '%is_riverways_admin%'
  ) THEN
    RAISE EXCEPTION 'FAIL: platform lead read policy is not restricted to Riverways administrators';
  END IF;

  SELECT * INTO r FROM public.consume_platform_event_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: first platform lead request should pass';
  END IF;

  FOR i IN 2..5 LOOP
    SELECT * INTO r FROM public.consume_platform_event_rate_limit(v_key);
    IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> i THEN
      RAISE EXCEPTION 'FAIL: request % should pass below threshold', i;
    END IF;
  END LOOP;

  SELECT * INTO r FROM public.consume_platform_event_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 6 OR r.retry_after <= 0 THEN
    RAISE EXCEPTION 'FAIL: sixth platform lead request did not lock out';
  END IF;

  SELECT * INTO r FROM public.consume_platform_event_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 6 THEN
    RAISE EXCEPTION 'FAIL: active platform lead lockout was not preserved';
  END IF;

  DELETE FROM public.platform_event_rate_limits WHERE key_hash = v_key;
  RAISE NOTICE 'PASS: platform lead limiter fails closed at threshold; browser access is denied';
END;
$$;

-- Create a synthetic platform lead and prove an ordinary authenticated user
-- cannot read it. The entire transaction is rolled back.
BEGIN;
INSERT INTO public.leads (business_id, full_name, company_name, email, interested_in, source, status)
VALUES (NULL, 'Ads Gate RLS Probe', 'Ads Gate Test', 'ads-gate-rls-probe@example.invalid', 'crm', 'other', 'new');

SELECT set_config(
  'ads_gate.platform_lead_id',
  (SELECT id::TEXT FROM public.leads WHERE email = 'ads-gate-rls-probe@example.invalid' ORDER BY created_at DESC LIMIT 1),
  true
);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000000', true);

DO $$
DECLARE
  v_id UUID := current_setting('ads_gate.platform_lead_id')::UUID;
  v_count INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM public.leads WHERE id = v_id;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: non-admin authenticated user can read a platform lead';
  END IF;
  RAISE NOTICE 'PASS: non-admin authenticated user cannot read platform leads';
END;
$$;
ROLLBACK;
