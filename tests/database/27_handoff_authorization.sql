-- ============================================
-- Handoff authorization (Phase E) — role and participant enforcement
-- ============================================
-- Confirms the closure migration replaced the membership-only handoff policies:
--   * a plain `staff` member cannot mutate a handoff they are not part of;
--   * a participant can act on their own handoff (accept/decline/complete);
--   * a dispatch role (manager) can dispatch across the team;
--   * a non-member of the business sees nothing;
--   * the status lifecycle rejects illegal jumps.
--
-- Negative control: reverting the policies to the membership-only rule (the
-- pre-fix state) makes TEST GROUP 2 fail, which is what proves the test is not
-- vacuous.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/27_handoff_authorization.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_dml_count(
  p_stmt text, p_expected int, p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_n int;
BEGIN
  EXECUTE p_stmt;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n <> p_expected THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_n;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

-- Denial helper: the statement must not take effect. UPDATE/DELETE under RLS
-- silently affect 0 rows; an INSERT that violates a WITH CHECK raises. Both are
-- a correct denial, so accept either and fail only if a row actually changed.
CREATE OR REPLACE FUNCTION tests.assert_denied(
  p_stmt text, p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation THEN
      RAISE NOTICE 'ok (denied with error): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (denied): %', p_description;
END $$;

-- Allow helper: the statement must take effect.
CREATE OR REPLACE FUNCTION tests.assert_allowed(
  p_stmt text, p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_n int;
BEGIN
  EXECUTE p_stmt;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed 0 rows', p_description;
  END IF;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ------------------------------------------------------------------
-- Fixture (as owner: bypasses RLS)
-- Participants of the seeded handoff: Other A (sender) and Staff A (receiver).
-- Outsider A is a plain staff member of the same business but NOT a participant.
-- ------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-1111-1111-111111111111', 'owner-a@biz-a.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),
    ('44444444-4444-4444-4444-444444444444', 'mgr-a@biz-a.test'),
    ('55555555-5555-5555-5555-555555555555', 'other-a@biz-a.test'),
    ('66666666-6666-6666-6666-666666666666', 'outsider-a@biz-a.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa00000-0000-0000-0000-000000000001', 'Org A Test'),
    ('bbb00000-0000-0000-0000-000000000001', 'Org B Test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Business A Test', 'aaa00000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Business B Test', 'bbb00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A',    'owner-a@biz-a.test',    'owner',   'owner'),
    ('aa000000-0000-0000-0000-000000000002', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Mgr A',      'mgr-a@biz-a.test',      'manager', 'staff'),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A',    'staff-a@biz-a.test',    'staff',   'staff'),
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '55555555-5555-5555-5555-555555555555', 'Other A',    'other-a@biz-a.test',    'staff',   'staff'),
    ('aa000000-0000-0000-0000-000000000005', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '66666666-6666-6666-6666-666666666666', 'Outsider A', 'outsider-a@biz-a.test', 'staff',   'staff'),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B',    'owner-b@biz-b.test',    'owner',   'owner')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.staff SET active = false, is_active = false
   WHERE id = 'aa000000-0000-0000-0000-000000000005';

  INSERT INTO public.handoffs (id, business_id, from_staff_id, to_staff_id, context, objective, status) VALUES
    ('11000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'aa000000-0000-0000-0000-000000000004', 'aa000000-0000-0000-0000-000000000003',
     'Ops handoff', 'Close the month', 'handed_off')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ------------------------------------------------------------------
-- Act as `authenticated` (RLS enforced)
-- ------------------------------------------------------------------
SET LOCAL ROLE authenticated;

-- TEST GROUP 1: a participant sees their own handoff; a non-member sees nothing.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.handoffs WHERE id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'Staff A (participant) can read the handoff they are part of');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE source_type = ''handoff''
      AND source_id = ''11000000-0000-0000-0000-000000000001''
      AND staff_id = ''aa000000-0000-0000-0000-000000000003''
      AND title = ''New handoff assigned''',
  ARRAY['1'], 'Dispatch creates an in-app notification for the recipient');

SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.handoffs WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'], 'Owner B (non-member) cannot read Business A handoffs');

-- TEST GROUP 2: a plain staff member who is NOT a participant cannot mutate it.
-- These are the assertions the pre-fix membership-only policy fails.
SELECT tests.set_user('66666666-6666-6666-6666-666666666666');
SELECT tests.assert_denied(
  'UPDATE public.handoffs SET status = ''completed''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Non-participant staff cannot UPDATE another member''s handoff');

SELECT tests.assert_denied(
  'DELETE FROM public.handoffs WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Non-participant staff cannot DELETE another member''s handoff');

SELECT tests.assert_denied(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000004'',
           ''aa000000-0000-0000-0000-000000000001'',
           ''forged'', ''handed_off'')',
  'Non-participant staff cannot author a handoff in others'' names');

-- TEST GROUP 3: a participant can act on their own handoff (positive control).
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_allowed(
  'UPDATE public.handoffs SET status = ''accepted''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Receiver can accept their own handoff');

SELECT tests.assert_results_eq(
  'SELECT (accepted_at IS NOT NULL)::text FROM public.handoffs
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['true'], 'Accepting stamps accepted_at');
SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE source_type = ''handoff''
      AND source_id = ''11000000-0000-0000-0000-000000000001''
      AND staff_id = ''aa000000-0000-0000-0000-000000000004''
      AND title = ''Handoff accepted''',
  ARRAY['1'], 'Accepting creates an in-app notification for the sender');

-- TEST GROUP 4: a dispatch role (manager) can manage any handoff in the business.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_allowed(
  'INSERT INTO public.handoffs (id, business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''11000000-0000-0000-0000-000000000002'',
           ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000002'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''dispatched by manager'', ''handed_off'')',
  'Manager can dispatch a handoff across the team');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE source_type = ''handoff''
      AND source_id = ''11000000-0000-0000-0000-000000000002''
      AND staff_id = ''aa000000-0000-0000-0000-000000000003''
      AND title = ''New handoff assigned''',
  ARRAY['1'], 'Manager dispatch notifies the selected recipient');

SELECT tests.assert_allowed(
  'UPDATE public.handoffs SET status = ''declined''
    WHERE id = ''11000000-0000-0000-0000-000000000002''',
  'Recipient can decline the handoff');

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE source_type = ''handoff''
      AND source_id = ''11000000-0000-0000-0000-000000000002''
      AND staff_id = ''aa000000-0000-0000-0000-000000000002''
      AND title = ''Handoff declined''',
  ARRAY['1'], 'Declining creates an in-app notification for the sender');

SELECT tests.assert_allowed(
  'UPDATE public.handoffs SET status = ''handed_off''
    WHERE id = ''11000000-0000-0000-0000-000000000002''',
  'Sender can re-dispatch a declined handoff');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE source_type = ''handoff''
      AND source_id = ''11000000-0000-0000-0000-000000000002''
      AND staff_id = ''aa000000-0000-0000-0000-000000000003''
      AND title = ''Handoff reassigned''',
  ARRAY['1'], 'Re-dispatch notifies the recipient again');

-- TEST GROUP 4b: dispatch authority does not permit cross-business participants.
-- The RLS manager role permits dispatch within Business A; the trigger must
-- still reject a Business B recipient and reassignment to a Business B sender.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_denied(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000002'',
           ''bb000000-0000-0000-0000-000000000001'',
           ''cross-business recipient'', ''handed_off'')',
  'Manager cannot dispatch a handoff to staff in another business');

SELECT tests.assert_denied(
  'UPDATE public.handoffs
      SET to_staff_id = ''bb000000-0000-0000-0000-000000000001''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Manager cannot reassign an existing handoff to another business');

SELECT tests.assert_denied(
  'UPDATE public.handoffs
      SET from_staff_id = ''bb000000-0000-0000-0000-000000000001''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Manager cannot forge a sender from another business');

SELECT tests.assert_denied(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000002'',
           ''aa000000-0000-0000-0000-000000000005'',
           ''inactive recipient'', ''handed_off'')',
  'Manager cannot dispatch to an inactive same-business recipient');

SELECT tests.assert_denied(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000005'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''inactive sender'', ''handed_off'')',
  'Manager cannot dispatch under an inactive same-business sender');

-- TEST GROUP 5: illegal status transitions are rejected.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
DO $$
BEGIN
  BEGIN
    UPDATE public.handoffs SET status = 'handed_off'
     WHERE id = '11000000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: accepted -> handed_off should be rejected';
  EXCEPTION WHEN raise_exception THEN
    IF position('TEST FAIL' IN SQLERRM) > 0 THEN RAISE; END IF;
    RAISE NOTICE 'ok: accepted -> handed_off is rejected';
  END;
END $$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
