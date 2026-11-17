-- ============================================
-- Channel / messaging authorization (Phase C + G)
-- ============================================
-- Proves the closure migration:
--   * removed the channels <-> channel_members policy recursion (reads no longer
--     error for authenticated users);
--   * hides private/direct channels and their messages from non-members;
--   * keeps public channels business-wide;
--   * refuses posting into an inaccessible channel or as another user;
--   * makes DELETE of your own message actually work (it was a silent no-op);
--   * refuses reactions to messages in inaccessible channels.
--
-- Negative control: restoring the pre-fix policies makes TEST GROUP 1 fail with
-- "infinite recursion detected in policy" and TEST GROUP 3 fail by exposing the
-- private channel — which is what proves the test is not vacuous.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/28_channel_messaging_authorization.sql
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

-- The statement must succeed. Used to prove the recursion is gone: pre-fix this
-- raises "infinite recursion detected in policy for relation channels".
CREATE OR REPLACE FUNCTION tests.assert_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (no error): %', p_description;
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

CREATE OR REPLACE FUNCTION tests.assert_allowed(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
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
-- Fixture: Business A + B. Staff A is a member of Business A but NOT of the
-- private/direct channels. Owner A is a member of every channel.
-- ------------------------------------------------------------------
DO $fixture$
DECLARE v_owner_a uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-1111-1111-111111111111', 'owner-a@biz-a.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa00000-0000-0000-0000-000000000001', 'Org A Chan'),
    ('bbb00000-0000-0000-0000-000000000001', 'Org B Chan')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Business A Chan', 'aaa00000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Business B Chan', 'bbb00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A', 'owner-a@biz-a.test', 'owner', 'owner'),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff'),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B', 'owner-b@biz-b.test', 'owner', 'owner')
  ON CONFLICT (id) DO NOTHING;

  v_owner_a := 'aa000000-0000-0000-0000-000000000001';

  INSERT INTO public.channels (id, business_id, name, type, created_by, is_private) VALUES
    ('c0000000-0000-0000-0000-00000000000a', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A public',  'public',  v_owner_a, false),
    ('c0000000-0000-0000-0000-00000000000b', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A private', 'private', v_owner_a, true),
    ('c0000000-0000-0000-0000-00000000000c', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A direct',  'direct',  v_owner_a, true),
    ('c0000000-0000-0000-0000-00000000000d', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'B public',  'public',  'bb000000-0000-0000-0000-000000000001', false),
    ('c0000000-0000-0000-0000-00000000000e', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A public unjoined', 'public', v_owner_a, false)
  ON CONFLICT (id) DO NOTHING;

  -- Only Owner A is a member of the private/direct channels; Staff A joins only
  -- the public one.
  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role) VALUES
    ('c0000000-0000-0000-0000-00000000000a', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000b', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000c', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000a', 'aa000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'member')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.messages (id, channel_id, sender_id, content) VALUES
    ('e0000000-0000-0000-0000-00000000000a', 'c0000000-0000-0000-0000-00000000000a', v_owner_a, 'public note'),
    ('e0000000-0000-0000-0000-00000000000b', 'c0000000-0000-0000-0000-00000000000b', v_owner_a, 'CONFIDENTIAL board note'),
    ('e0000000-0000-0000-0000-00000000000c', 'c0000000-0000-0000-0000-00000000000c', v_owner_a, 'PRIVATE dm note')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- TEST GROUP 1: reads no longer recurse (regression guard for the broken feature).
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_ok('SELECT count(*) FROM public.channels',
  'Staff A can read channels without policy recursion');
SELECT tests.assert_ok('SELECT count(*) FROM public.channel_members',
  'Staff A can read channel_members without policy recursion');
SELECT tests.assert_ok('SELECT count(*) FROM public.messages',
  'Staff A can read messages without policy recursion');

-- TEST GROUP 2: a business member sees public channels and their own channels only.
-- (Assert on specific ids: a business also gets a default public "general"
-- channel from a business-created trigger, so a total count is not stable.)
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE id = ''c0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'Staff A can see the public channel');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND type <> ''public''',
  ARRAY['0'], 'Staff A sees no non-public Business A channel');

-- TEST GROUP 3: private/direct channels are membership-only (the leak).
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE id = ''c0000000-0000-0000-0000-00000000000b''',
  ARRAY['0'], 'Staff A cannot see the private channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE id = ''c0000000-0000-0000-0000-00000000000c''',
  ARRAY['0'], 'Staff A cannot see the direct channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.messages WHERE channel_id = ''c0000000-0000-0000-0000-00000000000b''',
  ARRAY['0'], 'Staff A cannot read messages in the private channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members WHERE channel_id = ''c0000000-0000-0000-0000-00000000000b''',
  ARRAY['0'], 'Staff A cannot read membership of the private channel');

-- TEST GROUP 4: cross-tenant isolation.
SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'], 'Owner B cannot see Business A channels');

-- TEST GROUP 6: posting rules.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_allowed(
  'INSERT INTO public.messages (channel_id, sender_id, content)
   VALUES (''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''hi from staff A'')',
  'Staff A can post to the public channel they can access');

SELECT tests.assert_denied(
  'INSERT INTO public.messages (channel_id, sender_id, content)
   VALUES (''c0000000-0000-0000-0000-00000000000b'', ''aa000000-0000-0000-0000-000000000003'', ''leak attempt'')',
  'Staff A cannot post into the private channel');

SELECT tests.assert_denied(
  'INSERT INTO public.messages (channel_id, sender_id, content)
   VALUES (''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000001'', ''forged sender'')',
  'Staff A cannot post as another staff member');

-- TEST GROUP 6: DELETE of your own message works (was a silent no-op: no policy).
SELECT tests.assert_allowed(
  'DELETE FROM public.messages
    WHERE channel_id = ''c0000000-0000-0000-0000-00000000000a''
      AND sender_id = ''aa000000-0000-0000-0000-000000000003''',
  'Staff A can delete their own message');

SELECT tests.assert_denied(
  'DELETE FROM public.messages WHERE id = ''e0000000-0000-0000-0000-00000000000a''',
  'Staff A cannot delete another member''s message');

-- TEST GROUP 7: reactions require access to the message's channel.
SELECT tests.assert_denied(
  'INSERT INTO public.message_reactions (message_id, staff_id, emoji)
   VALUES (''e0000000-0000-0000-0000-00000000000b'', ''aa000000-0000-0000-0000-000000000003'', ''x'')',
  'Staff A cannot react to a message in an inaccessible channel');

-- TEST GROUP 8: membership writes cannot cross business boundaries or
-- self-join private/direct channels. The creator may invite active staff from
-- the same business, but cannot invite a foreign-business staff row.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_denied(
  'INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
   VALUES (''c0000000-0000-0000-0000-00000000000d'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''33333333-3333-3333-3333-333333333333'', ''member'')',
  'Staff A cannot self-join Business B public channel');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
   VALUES (''c0000000-0000-0000-0000-00000000000b'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''33333333-3333-3333-3333-333333333333'', ''member'')',
  'Staff A cannot self-join a private channel');

SELECT tests.assert_allowed(
  'INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
   VALUES (''c0000000-0000-0000-0000-00000000000e'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''33333333-3333-3333-3333-333333333333'', ''member'')',
  'Staff A can self-join a same-business public channel with legacy nullable activity flags');

-- Selected-business RPC contracts: explicit tenant arguments must match both
-- the caller's membership and the target channel/recipient.
SELECT tests.assert_ok(
  'SELECT public.join_channel(''c0000000-0000-0000-0000-00000000000e'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')',
  'join_channel accepts the selected business and a same-business public channel');
SELECT tests.assert_denied(
  'SELECT public.join_channel(''c0000000-0000-0000-0000-00000000000d'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')',
  'join_channel refuses a channel outside the supplied business');
SELECT tests.assert_denied(
  'SELECT public.join_channel(''c0000000-0000-0000-0000-00000000000b'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')',
  'join_channel refuses self-joining a private channel');
SELECT tests.assert_ok(
  'SELECT public.create_direct_channel(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''aa000000-0000-0000-0000-000000000001'')',
  'create_direct_channel creates a direct channel for a same-business recipient');
SELECT tests.assert_denied(
  'SELECT public.create_direct_channel(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''bb000000-0000-0000-0000-000000000001'')',
  'create_direct_channel refuses a recipient from another business');

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_allowed(
  'INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
   VALUES (''c0000000-0000-0000-0000-00000000000b'',
           ''aa000000-0000-0000-0000-000000000003'',
           ''33333333-3333-3333-3333-333333333333'', ''member'')',
  'Channel creator can invite active staff from the same business');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
   VALUES (''c0000000-0000-0000-0000-00000000000b'',
           ''bb000000-0000-0000-0000-000000000001'',
           ''22222222-2222-2222-2222-222222222222'', ''member'')',
  'Channel creator cannot invite staff from another business');

-- TEST GROUP 9: converting a message creates one ordinary open task, and the
-- source message must remain visible in the selected business.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT (
     public.create_task_from_message(
       ''e0000000-0000-0000-0000-00000000000a'',
       ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
       ''Follow up from message'',
       ''public note''
     ) =
     public.create_task_from_message(
       ''e0000000-0000-0000-0000-00000000000a'',
       ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
       ''Follow up from message'',
       ''public note''
     )
   )::text',
  ARRAY['true'], 'Retrying message-to-task conversion returns the same task id');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.tasks
    WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''
      AND title = ''Follow up from message''
      AND status = ''todo''',
  ARRAY['1'], 'Message conversion creates exactly one task in todo state');

SELECT tests.assert_denied(
  'SELECT public.create_task_from_message(
     ''e0000000-0000-0000-0000-00000000000a'',
     ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'',
     ''Cross-business task'',
     NULL
   )',
  'Message conversion refuses a mismatched business id');
SELECT tests.assert_denied(
  'SELECT public.create_task_from_message(
     ''e0000000-0000-0000-0000-00000000000c'',
     ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
     ''Private message task'',
     NULL
   )',
  'Message conversion refuses a private message the caller cannot access');
SELECT tests.assert_denied(
  'SELECT count(*) FROM public.message_task_links',
  'Clients cannot read the private message-task idempotency table');

DO $realtime$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'messages'
    ) OR NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'message_reactions'
    ) THEN
      RAISE EXCEPTION 'Chat message and reaction tables are not registered for Realtime';
    END IF;
    RAISE NOTICE 'ok: Chat messages and reactions are published for Realtime';
  ELSE
    RAISE NOTICE 'skip: supabase_realtime publication is absent in this database';
  END IF;
END
$realtime$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
