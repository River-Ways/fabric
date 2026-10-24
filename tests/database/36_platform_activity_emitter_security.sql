-- Platform activity emitter security regression tests.
-- Run against a disposable database after migrations:
-- psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/36_platform_activity_emitter_security.sql
BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.activity_assert_true(p_condition boolean, p_message text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_message;
  END IF;
END $$;
CREATE OR REPLACE FUNCTION tests.activity_assert_denied(p_business uuid)
RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
  PERFORM public.emit_platform_activity(
    'test.activity', 'security-test', p_business, 'completed', 'info',
    'web-app', NULL, '{"safe":"value"}'::jsonb
  );
  RETURN FALSE;
EXCEPTION WHEN SQLSTATE '42501' THEN
  RETURN TRUE;
END $$;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a6000000-0000-0000-0000-000000000001', 'activity-a@test.invalid'),
    ('b6000000-0000-0000-0000-000000000001', 'activity-b@test.invalid')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.organizations (id, name) VALUES
    ('a6600000-0000-0000-0000-000000000001', 'Activity Org A'),
    ('b6600000-0000-0000-0000-000000000001', 'Activity Org B')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a6660000-0000-0000-0000-000000000001', 'Activity Business A', 'a6600000-0000-0000-0000-000000000001'),
    ('b6660000-0000-0000-0000-000000000001', 'Activity Business B', 'b6600000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a6000000-0000-0000-0000-000000000001', 'a6660000-0000-0000-0000-000000000001', 'a6000000-0000-0000-0000-000000000001', 'Activity A', 'activity-a@test.invalid', 'staff', 'staff', TRUE, TRUE),
    ('b6000000-0000-0000-0000-000000000001', 'b6660000-0000-0000-0000-000000000001', 'b6000000-0000-0000-0000-000000000001', 'Activity B', 'activity-b@test.invalid', 'staff', 'staff', TRUE, TRUE)
  ON CONFLICT (id) DO NOTHING;
END
$fixtures$;

SELECT tests.activity_assert_true(
  public.sanitize_platform_payload(
    '{"ok":"kept","token":"drop","nested":{"refresh_token":"drop","label":"kept"},"items":[{"password":"drop","id":7}]}'::jsonb
  ) = '{"ok":"kept","nested":{"label":"kept"},"items":[{"id":7}]}'::jsonb,
  'sanitizer recursively strips secret-shaped keys from nested objects and arrays'
);

-- The assertions run after SET LOCAL ROLE authenticated, so that role needs
-- USAGE on this schema and EXECUTE on the helpers. Without this the suite fails
-- at its first in-role assertion with "permission denied for schema tests" — a
-- harness defect that looks exactly like the security regression the suite
-- exists to catch, which is the worst possible failure mode for a security
-- suite. The grants MUST precede the role switch: only the schema owner can
-- grant them.
--
-- The helpers are deliberately NOT SECURITY DEFINER: a definer helper would
-- execute emit_platform_activity as the owner and the authorization test would
-- pass without proving anything.
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.activity_assert_true(boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION tests.activity_assert_denied(uuid) TO authenticated;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"a6000000-0000-0000-0000-000000000001","role":"authenticated"}', TRUE);

SELECT tests.activity_assert_true(
  public.emit_platform_activity(
    'test.activity', 'security-test', 'a6660000-0000-0000-0000-000000000001',
    'completed', 'critical', 'cron', NULL,
    '{"safe":"kept","nested":{"api_key":"drop","value":1}}'::jsonb
  ) IS NOT NULL,
  'member can emit activity for their own business'
);

SELECT tests.activity_assert_true(
  tests.activity_assert_denied('b6660000-0000-0000-0000-000000000001'),
  'member cannot attribute activity to another business'
);

RESET ROLE;

SELECT tests.activity_assert_true(
  NOT EXISTS (
    SELECT 1 FROM public.platform_activity_events
    WHERE event_type = 'test.activity'
      AND business_id = 'a6660000-0000-0000-0000-000000000001'
      AND (payload ? 'api_key' OR payload #> '{nested,api_key}' IS NOT NULL)
  ),
  'persisted event payload contains no top-level or nested API key'
);

SELECT tests.activity_assert_true(
  (SELECT severity = 'info' FROM public.platform_activity_events
   WHERE event_type = 'test.activity'
     AND business_id = 'a6660000-0000-0000-0000-000000000001'
   ORDER BY id DESC LIMIT 1),
  'authenticated client cannot forge critical platform telemetry severity'
);

SELECT tests.activity_assert_true(
  position(
    'platform.account_type_label_changed'
    IN pg_get_functiondef('public.riverways_assign_account_type(uuid,text)'::regprocedure)
  ) > 0
  AND position(
    'security.permission_changed'
    IN pg_get_functiondef('public.riverways_assign_account_type(uuid,text)'::regprocedure)
  ) = 0,
  'account classification changes are not misreported as security permission changes'
);

ROLLBACK;
