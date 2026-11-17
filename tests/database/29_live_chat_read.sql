-- ============================================
-- Customer live-chat read path (Phase C) — LC-01
-- ============================================
-- `chat_conversations`/`chat_messages` had RLS enabled but no SELECT policy, so
-- the agent view was deny-by-default and could not load. This proves the read
-- path works for a business member and stays closed across tenants, and that
-- deletion is restricted to dispatch roles.
--
-- Negative control: dropping chat_conversations_select makes GROUP 1 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/29_live_chat_read.sql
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
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-1111-1111-111111111111', 'owner-a@biz-a.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),
    ('44444444-4444-4444-4444-444444444444', 'staff-a-isolated@biz-a.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa00000-0000-0000-0000-000000000001', 'Org A LC'),
    ('bbb00000-0000-0000-0000-000000000001', 'Org B LC')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Business A LC', 'aaa00000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Business B LC', 'bbb00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A', 'owner-a@biz-a.test', 'owner', 'owner'),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff'),
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Staff A Isolated', 'staff-a-isolated@biz-a.test', 'staff', 'staff'),
    ('bb000000-0000-0000-0000-000000000002', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '33333333-3333-3333-3333-333333333333', 'Staff A Manager B', 'staff-a-manager-b@biz-b.test', 'manager', 'staff'),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B', 'owner-b@biz-b.test', 'owner', 'owner')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.chat_conversations (id, business_id, client_name, client_email, status) VALUES
    ('f0000000-0000-0000-0000-00000000000a', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Customer A', 'cust-a@example.test', 'open'),
    ('f0000000-0000-0000-0000-00000000000b', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Customer B', 'cust-b@example.test', 'open')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.chat_messages (id, business_id, conversation_id, sender_type, sender_name, message) VALUES
    ('f1000000-0000-0000-0000-00000000000a', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'f0000000-0000-0000-0000-00000000000a', 'client', 'Customer A', 'Hello support'),
    ('f1000000-0000-0000-0000-00000000000b', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'f0000000-0000-0000-0000-00000000000b', 'client', 'Customer B', 'Hello from B')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Preserve a legacy row with NULL activity flags for the read-state test.
UPDATE public.staff SET active = NULL, is_active = NULL
WHERE id = 'aa000000-0000-0000-0000-000000000003';

SET LOCAL ROLE authenticated;

-- TEST GROUP 1: a business member can read their own business's conversations.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.chat_conversations
    WHERE id = ''f0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'Staff A can read their business live-chat conversation');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.chat_messages
    WHERE conversation_id = ''f0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'Staff A can read messages in that conversation');

-- TEST GROUP 2: cross-tenant isolation.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.chat_conversations
    WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'], 'Staff A cannot read Business B live-chat conversations');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.chat_messages
    WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'], 'Staff A cannot read Business B live-chat messages');

-- A user with memberships in both businesses must still manage the explicitly
-- selected tenant; get_current_staff() LIMIT 1 is not a valid tenant selector.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'WITH changed AS (
     UPDATE public.chat_conversations
     SET status = ''pending''
     WHERE id = ''f0000000-0000-0000-0000-00000000000b''
       AND business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''
     RETURNING id
   ) SELECT count(*) FROM changed',
  ARRAY['1'], 'Multi-business manager can update the selected Business B conversation');

-- Legacy nullable activity flags remain eligible for read-state updates.
SELECT tests.assert_results_eq(
  'SELECT public.mark_chat_conversation_read(''f0000000-0000-0000-0000-00000000000a'')::text',
  ARRAY['true'], 'Legacy active-null staff can mark their business conversation read');

-- TEST GROUP 3: deletion is dispatch-only.
SELECT tests.assert_denied(
  'DELETE FROM public.chat_messages WHERE id = ''f1000000-0000-0000-0000-00000000000a''',
  'Staff A cannot delete a live-chat message');

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.chat_conversations
    WHERE id = ''f0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'Owner A can read the conversation');

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
