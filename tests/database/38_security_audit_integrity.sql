-- Regression checks for pre-auth security audit integrity.
-- Run on a disposable migrated database:
-- psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/38_security_audit_integrity.sql
BEGIN;

-- Positive control: the deliberately narrow anonymous login-failure path must
-- actually write an audit row. The entire suite rolls back its fixture data.
DO $allowed$
DECLARE
  v_user_id uuid;
  v_success boolean;
  v_metadata jsonb;
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'anon', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  PERFORM public.log_security_event(
    'login_failed',
    NULL,
    'security-audit-allowlist@example.invalid',
    NULL, NULL, NULL,
    '{"reason":"bad-password","nested":{"refresh_token":"must-drop","note":"keep"}}'::jsonb,
    FALSE
  );

  SELECT user_id, success, metadata
    INTO v_user_id, v_success, v_metadata
    FROM public.security_audit_log
   WHERE email = 'security-audit-allowlist@example.invalid'
     AND event_type = 'login_failed'
   ORDER BY created_at DESC LIMIT 1;

  IF NOT FOUND OR v_user_id IS NOT NULL OR v_success IS DISTINCT FROM FALSE
     OR v_metadata #>> '{nested,refresh_token}' IS NOT NULL
     OR v_metadata #>> '{nested,note}' IS DISTINCT FROM 'keep' THEN
    RAISE EXCEPTION 'TEST FAIL: permitted anonymous failed-login event was not safely stored';
  END IF;

  PERFORM set_config('request.jwt.claim.role', '', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);
END
$allowed$;

DO $test$
DECLARE
  v_def text := pg_get_functiondef('public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)'::regprocedure);
BEGIN
  IF NOT has_function_privilege('anon', 'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous pre-auth telemetry entry point is unexpectedly unavailable';
  END IF;
  IF position('v_event_type <> ''login_failed''' IN v_def) = 0
     OR position('p_user_id IS NOT NULL' IN v_def) = 0
     OR position('p_business_id IS NOT NULL' IN v_def) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous path must restrict event type and caller-selected identity';
  END IF;
  IF position('p_user_id IS DISTINCT FROM v_actor' IN v_def) = 0
     OR position('sanitize_security_audit_metadata' IN v_def) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated identity binding and metadata sanitization must remain';
  END IF;
  IF position('v_role IS DISTINCT FROM ''service_role'' AND p_user_id IS NOT NULL' IN v_def) = 0
     OR position('v_role IS DISTINCT FROM ''service_role'' AND p_business_id IS NOT NULL' IN v_def) = 0
     OR position('CASE WHEN v_role = ''service_role'' THEN p_user_id ELSE v_actor END' IN v_def) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: trusted service attribution must not weaken authenticated identity checks';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated and trusted service audit writers must retain execution';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = 'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)'::regprocedure
      AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: audit writer must not expose PUBLIC execution';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)'::regprocedure
      AND NOT p.prosecdef
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: audit writer must retain security-definer execution';
  END IF;

  IF has_function_privilege('anon', 'public.sanitize_security_audit_metadata(jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous callers must not call metadata sanitizer directly';
  END IF;
END
$test$;

-- Execute negative authorization checks using request claims, not only source text.
-- The enclosing transaction rolls back any audit rows written during testing.
DO $authorization$
DECLARE
  v_denied boolean;
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'anon', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_success', NULL, 'test@example.invalid', NULL, NULL, NULL, '{}'::jsonb, TRUE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous caller could forge a successful login event';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_failed', '00000000-0000-0000-0000-000000000001'::uuid, 'test@example.invalid', NULL, NULL, NULL, '{}'::jsonb, FALSE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous caller could attribute an audit event to a user';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_failed', NULL, 'test@example.invalid', NULL, NULL,
      '00000000-0000-0000-0000-000000000002'::uuid, '{}'::jsonb, FALSE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous caller could attribute an audit event to a business';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_failed', NULL, 'test@example.invalid', NULL, NULL, NULL, '{}'::jsonb, TRUE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous caller could forge a successful outcome for a failed login';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_failed', NULL, NULL, NULL, NULL, NULL, '{}'::jsonb, FALSE);
  EXCEPTION WHEN invalid_parameter_value THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous login-failure event accepted without an identifier';
  END IF;
  -- Simulate an authenticated request with a known actor. This validates
  -- identity binding without needing to create users or alter production data.
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', true);

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_success',
      '00000000-0000-0000-0000-000000000004'::uuid,
      NULL, NULL, NULL, NULL, '{}'::jsonb, TRUE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated caller could forge another user identity';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.log_security_event('login_success', NULL,
      NULL, NULL, NULL, '00000000-0000-0000-0000-000000000005'::uuid,
      '{}'::jsonb, TRUE);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated caller could forge another business identity';
  END IF;

  -- Restore claims before leaving the test block; no role state should leak
  -- into subsequent regression assertions in this transaction.
  PERFORM set_config('request.jwt.claim.role', '', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);
END
$authorization$;

DO $sanitizer$
BEGIN
  IF public.sanitize_security_audit_metadata(
    '{"reason":"invalid_password","nested":{"api_key":"must-drop","label":"kept"},"items":[{"refresh_token":"drop","id":1}]}'::jsonb
  ) IS DISTINCT FROM '{"reason":"invalid_password","nested":{"label":"kept"},"items":[{"id":1}]}'::jsonb THEN
    RAISE EXCEPTION 'TEST FAIL: nested credential-shaped metadata was not sanitized';
  END IF;
END
$sanitizer$;
ROLLBACK;
