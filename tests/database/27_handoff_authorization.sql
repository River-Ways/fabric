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

  INSERT INTO public.handoffs (id, business_id, from_staff_id, to_staff_id, context, objective, status, deadline) VALUES
    ('11000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'aa000000-0000-0000-0000-000000000004', 'aa000000-0000-0000-0000-000000000003',
     'Ops handoff', 'Close the month', 'handed_off', NOW() - INTERVAL '1 minute')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Linked-record validation must not depend on the caller's SELECT RLS.
DO $linked_record_guard_security$
DECLARE
  v_is_definer BOOLEAN;
BEGIN
  SELECT prosecdef INTO v_is_definer
  FROM pg_proc
  WHERE oid = 'public.guard_handoff_linked_record()'::regprocedure;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p, unnest(COALESCE(p.proconfig, ARRAY[]::text[])) AS setting
    WHERE p.oid = 'public.guard_handoff_linked_record()'::regprocedure
      AND setting = 'search_path=pg_catalog, public, pg_temp'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: linked-record guard search_path is not pinned';
  END IF;
  IF v_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: linked-record guard is not SECURITY DEFINER';
  END IF;
END $linked_record_guard_security$;

-- The tenant check must lock the target row against concurrent deletion or reassignment.
DO $linked_record_guard_lock$
DECLARE
  v_definition TEXT;
BEGIN
  SELECT pg_get_functiondef('public.guard_handoff_linked_record()'::regprocedure)
    INTO v_definition;
  IF position('FOR SHARE' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: linked-record guard does not lock the target row';
  END IF;
END $linked_record_guard_lock$;

-- Linked records must exist in the same business.
DO $linked_record_guard$
BEGIN
  BEGIN
    UPDATE public.handoffs
       SET entity_type = 'task',
           entity_id = '99999999-9999-9999-9999-999999999999'
     WHERE id = '11000000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: unknown linked record should be rejected';
  EXCEPTION WHEN raise_exception THEN
    IF position('TEST FAIL' IN SQLERRM) > 0 THEN RAISE; END IF;
    RAISE NOTICE 'ok: unknown linked record is rejected';
  END;
END $linked_record_guard$;

-- GROUP 0: dispatch creates one recipient-scoped in-app notification.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND staff_id = ''aa000000-0000-0000-0000-000000000003''
      AND type = ''handoff_assigned'' AND related_id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'Dispatch creates one notification for the intended recipient');

-- GROUP 0B: overdue escalation notifies participants and management once.
SELECT tests.assert_results_eq(
  'SELECT public.escalate_overdue_handoffs()',
  ARRAY['4'], 'Overdue handoff notifies sender, recipient, owner and manager');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND type = ''handoff_overdue''
      AND related_id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['4'], 'Overdue escalation creates four scoped notifications');
SELECT tests.assert_results_eq(
  'SELECT public.escalate_overdue_handoffs()',
  ARRAY['0'], 'Overdue escalation does not send duplicate notifications');

-- A bounded worker must progress beyond its first 500 completed handoffs.
-- The initial fixture has already been delivered and must not occupy a slot.
INSERT INTO public.handoffs (
  id, business_id, from_staff_id, to_staff_id, context, status, deadline
)
SELECT
  md5('handoff-escalation-batch-' || n::text)::uuid,
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  'aa000000-0000-0000-0000-000000000004',
  'aa000000-0000-0000-0000-000000000003',
  'Batch handoff ' || n::text,
  'handed_off',
  NOW() - INTERVAL '2 minutes'
FROM generate_series(1, 501) AS n;

SELECT tests.assert_results_eq(
  'SELECT public.escalate_overdue_handoffs()',
  ARRAY['2000'], 'First escalation batch processes 500 handoffs for four recipients');
SELECT tests.assert_results_eq(
  'SELECT public.escalate_overdue_handoffs()',
  ARRAY['4'], 'Next escalation pass reaches the 501st handoff');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND type = ''handoff_overdue''
      AND source_type = ''handoff_escalation''',
  ARRAY['2004'], 'All 501 handoffs receive exactly four overdue notifications');

-- ------------------------------------------------------------------
-- Act as `authenticated` (RLS enforced)
-- ------------------------------------------------------------------
SET LOCAL ROLE authenticated;

-- TEST GROUP 1: a participant sees their own handoff; a non-member sees nothing.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.handoffs WHERE id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'Staff A (participant) can read the handoff they are part of');

SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.handoffs WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'], 'Owner B (non-member) cannot read Business A handoffs');

-- A recipient cannot create a row while impersonating its sender.
-- The caller is Staff A (the recipient), but the inserted sender is Other A.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_denied(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000004'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''forged recipient-originated dispatch'', ''handed_off'')',
  'Recipient cannot forge another staff member as the handoff sender');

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

SELECT tests.assert_denied(
  'UPDATE public.handoffs SET context = ''Tampered by recipient''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Recipient cannot rewrite handoff context');

-- The sender is a participant for visibility, but cannot reassign the row or
-- perform the recipient's lifecycle actions.
SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_denied(
  'UPDATE public.handoffs SET to_staff_id = ''aa000000-0000-0000-0000-000000000005''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Sender cannot reassign the recipient');
SELECT tests.assert_denied(
  'UPDATE public.handoffs SET status = ''completed''
    WHERE id = ''11000000-0000-0000-0000-000000000001''',
  'Sender cannot complete the recipient handoff');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');

-- Notification fan-out targets the original sender, not the receiver.
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND staff_id = ''aa000000-0000-0000-0000-000000000004''
      AND type = ''handoff_accepted'' AND related_id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'Accepting a handoff notifies its sender');
SET LOCAL ROLE authenticated;

-- TEST GROUP 4: a dispatch role (manager) can manage any handoff in the business.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_allowed(
  'INSERT INTO public.handoffs (business_id, from_staff_id, to_staff_id, context, status)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''aa000000-0000-0000-0000-000000000002'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''dispatched by manager'', ''handed_off'')',
  'Manager can dispatch a handoff across the team');

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND staff_id = ''aa000000-0000-0000-0000-000000000003''
      AND type = ''handoff_assigned'' AND message = ''dispatched by manager''',
  ARRAY['1'], 'Manager dispatch notifies the assigned staff member');
SET LOCAL ROLE authenticated;
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
DO $
BEGIN
  BEGIN
    UPDATE public.handoffs SET status = 'declined'
     WHERE business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
       AND context = 'dispatched by manager';
    RAISE EXCEPTION 'TEST FAIL: decline without a reason should be rejected';
  EXCEPTION WHEN raise_exception THEN
    IF position('TEST FAIL' IN SQLERRM) > 0 THEN RAISE; END IF;
    RAISE NOTICE 'ok: decline without a reason is rejected';
  END;
END $;
SELECT tests.assert_allowed(
  'UPDATE public.handoffs
      SET status = ''declined'', decline_reason = ''Missing required delivery evidence.''
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND context = ''dispatched by manager''',
  'Recipient can decline a handoff with a reason');
SELECT tests.assert_results_eq(
  'SELECT decline_reason FROM public.handoffs
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND context = ''dispatched by manager''',
  ARRAY['Missing required delivery evidence.'], 'Decline reason is stored on the handoff');
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND staff_id = ''aa000000-0000-0000-0000-000000000002''
      AND type = ''handoff_declined'' AND message LIKE ''dispatched by manager — Reason: Missing required delivery evidence.%''',
  ARRAY['1'], 'Declining a handoff sends the reason to its sender');
SET LOCAL ROLE authenticated;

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
END $;

-- A recipient can complete an accepted handoff. The sender receives one
-- completion notification.
UPDATE public.handoffs SET status = 'completed'
WHERE id = '11000000-0000-0000-0000-000000000001';
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND staff_id = ''aa000000-0000-0000-0000-000000000004''
      AND type = ''handoff_completed'' AND related_id = ''11000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'Completing a handoff notifies its sender');

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
