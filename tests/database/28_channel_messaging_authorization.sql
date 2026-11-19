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
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),
    ('44444444-4444-4444-4444-444444444444', 'staff-c@biz-a.test')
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
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Staff C', 'staff-c@biz-a.test', 'staff', 'staff'),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B', 'owner-b@biz-b.test', 'owner', 'owner')
  ON CONFLICT (id) DO NOTHING;

  v_owner_a := 'aa000000-0000-0000-0000-000000000001';

  INSERT INTO public.channels (id, business_id, name, type, created_by, is_private) VALUES
    ('c0000000-0000-0000-0000-00000000000a', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A public',  'public',  v_owner_a, false),
    ('c0000000-0000-0000-0000-00000000000b', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A private', 'private', v_owner_a, true),
    ('c0000000-0000-0000-0000-00000000000c', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A direct',  'direct',  v_owner_a, true),
    ('c0000000-0000-0000-0000-00000000000d', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'B public',  'public',  'bb000000-0000-0000-0000-000000000001', false),
    ('c0000000-0000-0000-0000-00000000000e', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'A public second', 'public', v_owner_a, false)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.channels (id, business_id, name, type, created_by, is_private, is_announcement)
  VALUES (
    'c0000000-0000-0000-0000-00000000000f',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'A announcements',
    'public',
    v_owner_a,
    false,
    true
  )
  ON CONFLICT (id) DO NOTHING;

  -- Owner A is the only initial member of the private/direct channels.
  -- The announcement-channel trigger separately joins all active Business A staff.
  INSERT INTO public.channel_members (channel_id, staff_id, user_id, role) VALUES
    ('c0000000-0000-0000-0000-00000000000a', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000b', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000c', v_owner_a, '11111111-1111-1111-1111-111111111111', 'owner'),
    ('c0000000-0000-0000-0000-00000000000a', 'aa000000-0000-0000-0000-000000000003', '33333333-3333-3333-3333-333333333333', 'member')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.messages (id, channel_id, sender_id, content) VALUES
    ('e0000000-0000-0000-0000-00000000000a', 'c0000000-0000-0000-0000-00000000000a', v_owner_a, 'public note'),
    ('e0000000-0000-0000-0000-00000000000b', 'c0000000-0000-0000-0000-00000000000b', v_owner_a, 'CONFIDENTIAL board note'),
    ('e0000000-0000-0000-0000-00000000000c', 'c0000000-0000-0000-0000-00000000000c', v_owner_a, 'PRIVATE dm note'),
    ('e0000000-0000-0000-0000-00000000000e', 'c0000000-0000-0000-0000-00000000000e', v_owner_a, 'second public channel root'),
    ('e0000000-0000-0000-0000-00000000000f', 'c0000000-0000-0000-0000-00000000000f', v_owner_a, 'Official company announcement')
  ON CONFLICT (id) DO NOTHING;

  -- Storage object fixtures are inserted by the database test owner. The
  -- following authenticated DELETE statements exercise the real RLS policies.
  INSERT INTO storage.objects (bucket_id, name, owner_id, metadata) VALUES
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000021', '33333333-3333-3333-3333-333333333333', '{"mimetype":"application/pdf","size":1024}'::jsonb),
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000022', '33333333-3333-3333-3333-333333333333', '{"mimetype":"application/pdf","size":1024}'::jsonb),
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000023', '33333333-3333-3333-3333-333333333333', '{"mimetype":"application/pdf","size":1024}'::jsonb),
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000d/bb000000-0000-0000-0000-000000000001/eeeeeeee-0000-0000-0000-000000000024', '22222222-2222-2222-2222-222222222222', '{"mimetype":"application/pdf","size":1024}'::jsonb),
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000b/aa000000-0000-0000-0000-000000000001/eeeeeeee-0000-0000-0000-000000000025', '11111111-1111-1111-1111-111111111111', '{"mimetype":"application/pdf","size":1024}'::jsonb),
    ('message-attachments', 'c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000029', '33333333-3333-3333-3333-333333333333', '{"mimetype":"application/pdf","size":1024}'::jsonb),
     ('message-attachments', 'c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000001/eeeeeeee-0000-0000-0000-000000000031', '11111111-1111-1111-1111-111111111111', '{"mimetype":"application/pdf","size":1024}'::jsonb)
  ON CONFLICT (bucket_id, name) DO NOTHING;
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

-- TEST GROUP 5: posting rules.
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

-- TEST GROUP 8: thread integrity. A reply must stay in the parent's channel
-- and must point to a root message, not another reply.
SELECT tests.assert_allowed(
  'INSERT INTO public.messages (id, channel_id, sender_id, content, parent_id)
   VALUES (''e0000000-0000-0000-0000-000000000010'', ''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''valid reply'', ''e0000000-0000-0000-0000-00000000000a'')',
  'Staff A can reply to a root message in the same channel');

SELECT tests.assert_denied(
  'INSERT INTO public.messages (channel_id, sender_id, content, parent_id)
   VALUES (''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''cross-channel reply'', ''e0000000-0000-0000-0000-00000000000e'')',
  'Staff A cannot reply to a message in another channel');

SELECT tests.assert_denied(
  'INSERT INTO public.messages (channel_id, sender_id, content, parent_id)
   VALUES (''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''nested reply'', ''e0000000-0000-0000-0000-000000000010'')',
  'A reply cannot target another reply');

-- TEST GROUP 9: create a private group atomically and reject cross-tenant members.
SELECT tests.assert_allowed(
  'SELECT public.create_private_channel(''ops-group'', ARRAY[''aa000000-0000-0000-0000-000000000001'']::uuid[])',
  'Staff A can create a private group with an active colleague');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE name = ''ops-group'' AND type = ''private''',
  ARRAY['1'], 'The private group channel is persisted');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.name = ''ops-group''',
  ARRAY['2'], 'The creator and selected colleague are both members');

SELECT tests.assert_denied(
  'SELECT public.create_private_channel(''cross-tenant-group'', ARRAY[''bb000000-0000-0000-0000-000000000001'']::uuid[])',
  'Staff A cannot add a member from another business');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE name = ''cross-tenant-group''',
  ARRAY['0'], 'A rejected cross-tenant group leaves no partial channel');

-- TEST GROUP 10: read receipts are scoped to channels the member can access.
SELECT tests.assert_allowed(
  'INSERT INTO public.channel_reads (channel_id, staff_id, last_read_at)
   VALUES (''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', now())
   ON CONFLICT (channel_id, staff_id) DO UPDATE SET last_read_at = EXCLUDED.last_read_at',
  'Staff A can record a read receipt for an accessible channel');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_reads (channel_id, staff_id, last_read_at)
   VALUES (''c0000000-0000-0000-0000-00000000000b'', ''aa000000-0000-0000-0000-000000000003'', now())
   ON CONFLICT (channel_id, staff_id) DO UPDATE SET last_read_at = EXCLUDED.last_read_at',
  'Staff A cannot record a read receipt for an inaccessible private channel');

-- TEST GROUP 11: message mentions notify only active members who can read the channel.
SELECT tests.assert_allowed(
  'INSERT INTO public.messages (id, channel_id, sender_id, content, mentions)
   SELECT ''e0000000-0000-0000-0000-000000000011'', c.id,
          ''aa000000-0000-0000-0000-000000000003'', ''Please review this update'',
          ARRAY[
            ''11111111-1111-1111-1111-111111111111''::uuid,
            ''44444444-4444-4444-4444-444444444444''::uuid,
            ''22222222-2222-2222-2222-222222222222''::uuid,
            ''33333333-3333-3333-3333-333333333333''::uuid
          ]
     FROM public.channels c
    WHERE c.name = ''ops-group''',
  'Staff A can post a message with candidate mentions in their private group');

SELECT tests.assert_results_eq(
  'SELECT unnest(m.mentions)::text FROM public.messages m WHERE m.id = ''e0000000-0000-0000-0000-000000000011'' ORDER BY 1',
  ARRAY['11111111-1111-1111-1111-111111111111'],
  'Only the active colleague in the private group remains mentioned');

RESET ROLE;

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'' AND staff_id = ''aa000000-0000-0000-0000-000000000001'' AND user_id = ''11111111-1111-1111-1111-111111111111'' AND type = ''mention'' AND category = ''social'' AND channel = ''in_app'' AND data->>''message_id'' = ''e0000000-0000-0000-0000-000000000011'' AND body = ''You were mentioned in a channel message.''',
  ARRAY['1'], 'A tenant-scoped generic mention notification is sent only to the authorized group member');

-- Return to the authenticated Staff A context after checking the notification
-- as the test owner. Groups 12 onward must execute under RLS.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');

-- TEST GROUP 12: channel message search uses the same RLS boundary as message reads.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.messages WHERE content ILIKE ''%public note%''',
  ARRAY['1'], 'Search can find a message in an accessible channel');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.messages WHERE content ILIKE ''%CONFIDENTIAL board note%''',
  ARRAY['0'], 'Search cannot reveal messages in an inaccessible private channel');

-- TEST GROUP 13: message-to-task conversion is authorized and idempotent.
SELECT tests.assert_allowed(
  'SELECT public.create_task_from_message(''e0000000-0000-0000-0000-00000000000a'')',
  'Staff A can create a task from an accessible channel message');

SELECT tests.assert_allowed(
  'SELECT public.create_task_from_message(''e0000000-0000-0000-0000-00000000000a'')',
  'Retry returns the existing task for the same source message');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.tasks WHERE source_message_id = ''e0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'A message creates no duplicate tasks on retry');

SELECT tests.assert_denied(
  'SELECT public.create_task_from_message(''e0000000-0000-0000-0000-00000000000b'')',
  'Staff A cannot create a task from an inaccessible private-channel message');

-- TEST GROUP 14: announcement channels auto-join the business and restrict root posts.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members WHERE channel_id = ''c0000000-0000-0000-0000-00000000000f''',
  ARRAY['3'], 'All active business staff join an announcement channel');

SELECT tests.assert_denied(
  'INSERT INTO public.channels (business_id, name, type, created_by, is_private, is_announcement)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''staff-announcement-attempt'', ''public'', ''aa000000-0000-0000-0000-000000000003'', false, true)',
  'Staff cannot create an announcement channel');

SELECT tests.assert_denied(
  'INSERT INTO public.messages (channel_id, sender_id, content)
   VALUES (''c0000000-0000-0000-0000-00000000000f'', ''aa000000-0000-0000-0000-000000000003'', ''unauthorized root announcement'')',
  'Staff cannot publish a root announcement');

SELECT tests.assert_allowed(
  'INSERT INTO public.messages (channel_id, sender_id, content, parent_id)
   VALUES (''c0000000-0000-0000-0000-00000000000f'', ''aa000000-0000-0000-0000-000000000003'', ''staff reply'', ''e0000000-0000-0000-0000-00000000000f'')',
  'Staff can reply to an announcement thread');

RESET ROLE;
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.messages (channel_id, sender_id, content, message_type)
   VALUES (''c0000000-0000-0000-0000-00000000000f'', ''aa000000-0000-0000-0000-000000000001'', ''Owner root announcement'', ''announcement'')',
  'Owner can publish a root announcement');

RESET ROLE;
SELECT tests.assert_denied(
  'UPDATE public.messages SET channel_id = ''c0000000-0000-0000-0000-00000000000e'' WHERE id = ''e0000000-0000-0000-0000-00000000000a''',
  'A root message with replies cannot be moved to another channel');


-- TEST GROUP 15: message attachments require channel membership, correct authorship and safe MIME.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.messages (id, channel_id, sender_id, content)
   VALUES (''e0000000-0000-0000-0000-000000000015'', ''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''attachment test message'')',
  'Staff A can create the source message for an attachment');

SELECT tests.assert_allowed(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''aaaaaaaa-0000-0000-0000-000000000015'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000015'', ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/aaaaaaaa-0000-0000-0000-000000000015'', ''brief.pdf'', ''application/pdf'', 1024)',
  'Staff A can register an attachment for their own accessible-channel message');

SELECT tests.assert_denied(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''bbbbbbbb-0000-0000-0000-000000000015'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000015'', ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/aaaaaaaa-0000-0000-0000-000000000015'', ''mismatched-id.pdf'', ''application/pdf'', 1024)',
  'Attachment metadata cannot point to a different object UUID');

SELECT tests.assert_denied(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''bbbbbbbb-0000-0000-0000-000000000015'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000b'', NULL, ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000b/aa000000-0000-0000-0000-000000000003/bbbbbbbb-0000-0000-0000-000000000015'', ''private.pdf'', ''application/pdf'', 1024)',
  'Staff A cannot register an attachment in an inaccessible private channel');

SELECT tests.assert_denied(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''cccccccc-0000-0000-0000-000000000015'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000015'', ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/cccccccc-0000-0000-0000-000000000015'', ''payload.exe'', ''application/x-msdownload'', 1024)',
  'Disallowed executable attachment MIME types are rejected');

SELECT tests.assert_denied(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''dddddddd-0000-0000-0000-000000000015'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000015'', ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/dddddddd-0000-0000-0000-000000000015'', ''wrong-channel.pdf'', ''application/pdf'', 1024)',
  'An attachment cannot claim a different message channel');

-- TEST GROUP 16: channel pins are shared only with channel members.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.channel_message_pins (business_id, channel_id, message_id, pinned_by_staff_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'')',
  'A channel member can pin a root message in that channel');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_message_pins WHERE channel_id = ''c0000000-0000-0000-0000-00000000000a'' AND message_id = ''e0000000-0000-0000-0000-00000000000a''',
  ARRAY['1'], 'The channel pin is persisted once');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_message_pins (business_id, channel_id, message_id, pinned_by_staff_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000b'', ''e0000000-0000-0000-0000-00000000000b'', ''aa000000-0000-0000-0000-000000000003'')',
  'A member cannot pin a message in an inaccessible private channel');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_message_pins (business_id, channel_id, message_id, pinned_by_staff_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-00000000000b'', ''aa000000-0000-0000-0000-000000000003'')',
  'A pin cannot attach a message from a different channel');

SELECT tests.assert_allowed(
  'INSERT INTO public.messages (id, channel_id, sender_id, content, parent_id)
   VALUES (''e0000000-0000-0000-0000-000000000016'', ''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''reply for pin test'', ''e0000000-0000-0000-0000-00000000000a'')',
  'Staff A can create a reply for the root-only pin test');

SELECT tests.assert_denied(
  'INSERT INTO public.channel_message_pins (business_id, channel_id, message_id, pinned_by_staff_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000016'', ''aa000000-0000-0000-0000-000000000003'')',
  'Replies cannot be pinned; only root messages can be pinned');

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_denied(
  'DELETE FROM public.channel_message_pins WHERE message_id = ''e0000000-0000-0000-0000-00000000000a''',
  'An ordinary channel member cannot remove another member pin');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');

RESET ROLE;

-- TEST GROUP 18: moderator attachment cleanup is scoped to the business and channel.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;

SELECT tests.assert_denied(
  'DELETE FROM public.message_attachments WHERE message_id = ''e0000000-0000-0000-0000-000000000015''',
  'A non-uploader staff member cannot delete another member attachment');

RESET ROLE;
UPDATE public.staff SET role = 'manager'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'DELETE FROM public.message_attachments WHERE message_id = ''e0000000-0000-0000-0000-000000000015''',
  'A channel manager can clean up an attachment during message deletion');

RESET ROLE;
UPDATE public.staff SET role = 'staff'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';

-- TEST GROUP 19: message deletion preserves the attachment manifest for cleanup retry.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.messages (id, channel_id, sender_id, content)
   VALUES (''e0000000-0000-0000-0000-000000000019'', ''c0000000-0000-0000-0000-00000000000a'', ''aa000000-0000-0000-0000-000000000003'', ''cleanup recovery test'')',
  'Staff A can create the message used for cleanup recovery');

SELECT tests.assert_allowed(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''eeeeeeee-0000-0000-0000-000000000019'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000019'', ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000019'', ''recovery.pdf'', ''application/pdf'', 1024)',
  'Staff A can create the attachment manifest for cleanup recovery');

SELECT tests.assert_allowed(
  'DELETE FROM public.messages WHERE id = ''e0000000-0000-0000-0000-000000000019''',
  'Staff A can delete the message while preserving the attachment manifest for Storage cleanup');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.message_attachments WHERE object_path = ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000019'' AND message_id IS NULL',
  ARRAY['1'], 'The attachment manifest survives message deletion for cleanup retry');

SELECT tests.assert_allowed(
  'DELETE FROM public.message_attachments WHERE object_path = ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000019''',
  'The uploader can remove the orphaned attachment manifest after Storage cleanup');

RESET ROLE;

-- TEST GROUP 20: failed upload rollback can leave a safe, retryable orphan manifest.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''ffffffff-0000-0000-0000-000000000020'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', NULL, ''aa000000-0000-0000-0000-000000000003'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/ffffffff-0000-0000-0000-000000000020'', ''rollback-recovery.pdf'', ''application/pdf'', 1024)',
  'Uploader can register an orphan manifest when Storage rollback fails');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.message_attachments WHERE message_id IS NULL AND object_path LIKE ''%ffffffff-0000-0000-0000-000000000020''',
  ARRAY['1'], 'Failed upload recovery manifest is persisted without message content');

RESET ROLE;
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;

SELECT tests.assert_denied(
  'DELETE FROM public.message_attachments WHERE object_path LIKE ''%ffffffff-0000-0000-0000-000000000020''',
  'A different ordinary staff member cannot delete another uploader orphan manifest');

RESET ROLE;
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'DELETE FROM public.message_attachments WHERE object_path LIKE ''%ffffffff-0000-0000-0000-000000000020''',
  'Uploader can clean up their failed-upload orphan manifest');

RESET ROLE;

-- TEST GROUP 21: private Storage object DELETE policy enforces uploader, moderator and tenant scope.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'DELETE FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000021''',
  'Uploader can delete their own private message attachment object');

RESET ROLE;
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;

SELECT tests.assert_denied(
  'DELETE FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000022''',
  'A different ordinary staff member cannot delete another uploader Storage object');

RESET ROLE;
UPDATE public.staff SET role = 'manager'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'DELETE FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000023''',
  'A channel manager can delete another member private Storage object');

RESET ROLE;
UPDATE public.staff SET role = 'staff'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_denied(
  'DELETE FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000024''',
  'A staff member cannot delete a private Storage object from another business');

RESET ROLE;

-- TEST GROUP 22: private Storage object SELECT and INSERT policies enforce channel and uploader scope.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000029''',
  ARRAY['1'], 'A channel member can read a private attachment object in an accessible channel');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000025''',
  ARRAY['0'], 'A non-member cannot read a private attachment object in another private channel');

SELECT tests.assert_allowed(
  'INSERT INTO storage.objects (bucket_id, name, owner_id, metadata)
   VALUES (''message-attachments'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000026'', ''33333333-3333-3333-3333-333333333333'', ''{"mimetype":"application/pdf","size":1024}''::jsonb)',
  'A channel member can upload an object under their own staff path');

SELECT tests.assert_denied(
  'INSERT INTO storage.objects (bucket_id, name, owner_id, metadata)
   VALUES (''message-attachments'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000004/eeeeeeee-0000-0000-0000-000000000027'', ''33333333-3333-3333-3333-333333333333'', ''{"mimetype":"application/pdf","size":1024}''::jsonb)',
  'A channel member cannot upload an object under another staff member path');

SELECT tests.assert_denied(
  'INSERT INTO storage.objects (bucket_id, name, owner_id, metadata)
   VALUES (''message-attachments'', ''c0000000-0000-0000-0000-00000000000d/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000028'', ''33333333-3333-3333-3333-333333333333'', ''{"mimetype":"application/pdf","size":1024}''::jsonb)',
  'A channel member cannot upload an object into another business channel');

SELECT tests.assert_denied(
  'INSERT INTO storage.objects (bucket_id, name, owner_id, metadata)
   VALUES (''message-attachments'', ''zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz/aa000000-0000-0000-0000-000000000003/eeeeeeee-0000-0000-0000-000000000030'', ''33333333-3333-3333-3333-333333333333'', ''{"mimetype":"application/pdf","size":1024}''::jsonb)',
  'Malformed UUID object paths are rejected without unsafe UUID casts');

RESET ROLE;
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name LIKE ''%eeeeeeee-0000-0000-0000-000000000025''',
  ARRAY['1'], 'A private-channel member can read its private attachment object');

RESET ROLE;

-- TEST GROUP 17: offboarding revokes channel, search, pin and attachment access.
RESET ROLE;
UPDATE public.staff SET is_active = false, active = false
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.messages WHERE id IN (''e0000000-0000-0000-0000-00000000000a'', ''e0000000-0000-0000-0000-000000000015'')',
  ARRAY['0'], 'An offboarded staff member cannot read channel history or search results');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.message_attachments WHERE message_id = ''e0000000-0000-0000-0000-000000000015''',
  ARRAY['0'], 'An offboarded staff member cannot read attachment metadata');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_message_pins WHERE message_id = ''e0000000-0000-0000-0000-00000000000a''',
  ARRAY['0'], 'An offboarded staff member cannot read channel pins');

RESET ROLE;

-- TEST GROUP 23: private Realtime presence policies define canonical UUID guards.
-- The bare PostgreSQL CI shim does not install Supabase Realtime. When the
-- schema exists, assert that both policies use the canonical UUID guard.
DO $test$
BEGIN
  IF to_regclass('realtime.messages') IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1
        FROM pg_policies
       WHERE schemaname = 'realtime'
         AND tablename = 'messages'
         AND policyname = 'chat_presence_realtime_select'
         AND qual LIKE '%[0-9a-fA-F]{8}%'
    ) THEN
      RAISE EXCEPTION 'Realtime presence SELECT policy is missing its canonical UUID guard.';
    END IF;
    IF NOT EXISTS (
      SELECT 1
        FROM pg_policies
       WHERE schemaname = 'realtime'
         AND tablename = 'messages'
         AND policyname = 'chat_presence_realtime_insert'
         AND with_check LIKE '%[0-9a-fA-F]{8}%'
    ) THEN
      RAISE EXCEPTION 'Realtime presence INSERT policy is missing its canonical UUID guard.';
    END IF;
  END IF;
END
$test$;

-- TEST GROUP 24: attachment metadata cannot be deleted while its Storage object remains.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;

SELECT tests.assert_allowed(
  'INSERT INTO public.message_attachments (id, business_id, channel_id, message_id, uploader_staff_id, object_path, file_name, mime_type, size_bytes)
   VALUES (''eeeeeeee-0000-0000-0000-000000000031'', ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''c0000000-0000-0000-0000-00000000000a'', NULL, ''aa000000-0000-0000-0000-000000000001'', ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000001/eeeeeeee-0000-0000-0000-000000000031'', ''manifest-guard.pdf'', ''application/pdf'', 1024)',
  'The uploader can register a channel-scoped attachment manifest');

SELECT tests.assert_denied(
  'DELETE FROM public.message_attachments WHERE id = ''eeeeeeee-0000-0000-0000-000000000031''',
  'Attachment metadata cannot be deleted while its private Storage object exists');

SELECT tests.assert_allowed(
  'DELETE FROM storage.objects WHERE bucket_id = ''message-attachments'' AND name = ''c0000000-0000-0000-0000-00000000000a/aa000000-0000-0000-0000-000000000001/eeeeeeee-0000-0000-0000-000000000031''',
  'The uploader can remove the private Storage object first');

SELECT tests.assert_allowed(
  'DELETE FROM public.message_attachments WHERE id = ''eeeeeeee-0000-0000-0000-000000000031''',
  'The uploader can delete the manifest after Storage confirms object removal');

RESET ROLE;



-- TEST GROUP 25: team channels use canonical assignments and revoke access when assignments end.
RESET ROLE;
INSERT INTO public.departments (id, business_id, name, is_active)
VALUES ('d0000000-0000-0000-0000-000000000001',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Collaboration Department', true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.teams (id, business_id, department_id, name, lead_id, is_active)
VALUES ('d0000000-0000-0000-0000-000000000002',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        'd0000000-0000-0000-0000-000000000001',
        'Collaboration Team', 'aa000000-0000-0000-0000-000000000001', true)
ON CONFLICT (id) DO NOTHING;

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;
SELECT public.create_team_channel('d0000000-0000-0000-0000-000000000002');
RESET ROLE;

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;
SELECT tests.assert_denied(
  'SELECT public.create_team_channel(''d0000000-0000-0000-0000-000000000002'')',
  'An ordinary staff member cannot create a team channel when they are not its lead');
RESET ROLE;

-- Add an active assignment after channel creation. The trigger must add the
-- staff member to channel_members and scoped-channel access must now succeed.
INSERT INTO public.staff_assignments
  (staff_id, department_id, team_id, role_in_dept, start_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000003',
   'd0000000-0000-0000-0000-000000000001',
   'd0000000-0000-0000-0000-000000000002',
   'member', CURRENT_DATE, true, true)
ON CONFLICT DO NOTHING;

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002''',
  ARRAY['1'], 'An active team assignee can discover their private team channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.get_my_channels() WHERE id = (SELECT id FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002'')',
  ARRAY['1'], 'The channel-list RPC returns an active team channel to its assignee');
RESET ROLE;

DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002''',
  ARRAY['0'], 'Ending a team assignment revokes access to its scoped channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.get_my_channels() WHERE id = (SELECT id FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002'')',
  ARRAY['0'], 'The channel-list RPC hides a team channel after assignment ends');
RESET ROLE;

-- TEST GROUP 26: department channels are private and assignment-scoped.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;
SELECT public.create_department_channel('d0000000-0000-0000-0000-000000000001');
RESET ROLE;

INSERT INTO public.staff_assignments
  (staff_id, department_id, role_in_dept, start_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000003',
   'd0000000-0000-0000-0000-000000000001',
   'member', CURRENT_DATE, true, true)
ON CONFLICT DO NOTHING;

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''department'' AND scope_id = ''d0000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'An active department assignee can discover their private department channel');
RESET ROLE;

DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND department_id = 'd0000000-0000-0000-0000-000000000001';

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''department'' AND scope_id = ''d0000000-0000-0000-0000-000000000001''',
  ARRAY['0'], 'Ending a department assignment revokes access to its scoped channel');
RESET ROLE;


-- TEST GROUP 27: organization channel RPCs reject cross-tenant identifiers.
RESET ROLE;
INSERT INTO public.teams (id, business_id, name, lead_id, is_active)
VALUES ('d0000000-0000-0000-0000-000000000003',
        'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
        'Business B Team', 'bb000000-0000-0000-0000-000000000001', true)
ON CONFLICT (id) DO NOTHING;

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_denied(
  'SELECT public.create_team_channel(''d0000000-0000-0000-0000-000000000003'')',
  'A staff member cannot create or join a team channel from another business');
SELECT tests.assert_denied(
  'SELECT public.create_department_channel(''d0000000-0000-0000-0000-000000000001'')',
  'An ordinary staff member cannot create a department channel without authority');
RESET ROLE;


-- TEST GROUP 28: team leads, department heads and managers receive scoped access.
RESET ROLE;
UPDATE public.teams
   SET lead_id = 'aa000000-0000-0000-0000-000000000004'
 WHERE id = 'd0000000-0000-0000-0000-000000000002';
UPDATE public.departments
   SET head_staff_id = 'aa000000-0000-0000-0000-000000000004'
 WHERE id = 'd0000000-0000-0000-0000-000000000001';

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002''',
  ARRAY['1'], 'The active team lead can access the team channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''department'' AND scope_id = ''d0000000-0000-0000-0000-000000000001''',
  ARRAY['1'], 'The canonical department head can access the department channel');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type = ''team'' AND c.scope_id = ''d0000000-0000-0000-0000-000000000002'' AND cm.staff_id = ''aa000000-0000-0000-0000-000000000004''',
  ARRAY['1'], 'Changing the team lead synchronizes channel membership');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type = ''department'' AND c.scope_id = ''d0000000-0000-0000-0000-000000000001'' AND cm.staff_id = ''aa000000-0000-0000-0000-000000000004''',
  ARRAY['1'], 'Changing the department head synchronizes channel membership');
RESET ROLE;

-- Changing the authoritative leadership records removes the former leader.
UPDATE public.teams
   SET lead_id = 'aa000000-0000-0000-0000-000000000001'
 WHERE id = 'd0000000-0000-0000-0000-000000000002';
UPDATE public.departments
   SET head_staff_id = 'aa000000-0000-0000-0000-000000000001'
 WHERE id = 'd0000000-0000-0000-0000-000000000001';
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type IN (''team'', ''department'')',
  ARRAY['0'], 'Replacing a team lead or department head revokes former leader access');
RESET ROLE;

UPDATE public.staff SET role = 'manager'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type IN (''team'', ''department'')',
  ARRAY['2'], 'An active business manager can access scoped organization channels');
RESET ROLE;

UPDATE public.staff SET role = 'staff'
 WHERE id = 'aa000000-0000-0000-0000-000000000004';
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type IN (''team'', ''department'')',
  ARRAY['0'], 'Demotion revokes scoped governance access without an assignment');
RESET ROLE;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type IN (''team'', ''department'') AND cm.staff_id = ''aa000000-0000-0000-0000-000000000004''',
  ARRAY['0'], 'Demotion removes stale scoped channel membership rows');

-- TEST GROUP 29: deactivating an organization scope revokes its channel access.
RESET ROLE;
INSERT INTO public.staff_assignments
  (staff_id, department_id, team_id, role_in_dept, start_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000003',
   'd0000000-0000-0000-0000-000000000001',
   'd0000000-0000-0000-0000-000000000002',
   'member', CURRENT_DATE, true, true)
ON CONFLICT DO NOTHING;

UPDATE public.teams SET is_active = false
 WHERE id = 'd0000000-0000-0000-0000-000000000002';
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''team'' AND scope_id = ''d0000000-0000-0000-0000-000000000002''',
  ARRAY['0'], 'Deactivating a team revokes access despite an active assignment');
RESET ROLE;

UPDATE public.teams SET is_active = true
 WHERE id = 'd0000000-0000-0000-0000-000000000002';
UPDATE public.departments SET is_active = false
 WHERE id = 'd0000000-0000-0000-0000-000000000001';
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channels WHERE scope_type = ''department'' AND scope_id = ''d0000000-0000-0000-0000-000000000001''',
  ARRAY['0'], 'Deactivating a department revokes access despite an active assignment');
RESET ROLE;

UPDATE public.departments SET is_active = true
 WHERE id = 'd0000000-0000-0000-0000-000000000001';
DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';


-- TEST GROUP 30: future or expired lead assignments cannot authorize channel creation.
RESET ROLE;
INSERT INTO public.staff_assignments
  (staff_id, team_id, role_in_dept, start_date, end_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000003',
   'd0000000-0000-0000-0000-000000000002',
   'lead', CURRENT_DATE + 1, NULL, false, true)
ON CONFLICT DO NOTHING;

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_denied(
  'SELECT public.create_team_channel(''d0000000-0000-0000-0000-000000000002'')',
  'A future team-lead assignment cannot authorize channel creation');
RESET ROLE;

UPDATE public.staff_assignments
   SET start_date = CURRENT_DATE - 10, end_date = CURRENT_DATE - 1
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SET LOCAL ROLE authenticated;
SELECT tests.assert_denied(
  'SELECT public.create_team_channel(''d0000000-0000-0000-0000-000000000002'')',
  'An expired team-lead assignment cannot authorize channel creation');
RESET ROLE;

DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';


-- TEST GROUP 31: staff offboarding removes scoped membership and reactivation restores it.
RESET ROLE;
INSERT INTO public.staff_assignments
  (staff_id, team_id, role_in_dept, start_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000003',
   'd0000000-0000-0000-0000-000000000002',
   'member', CURRENT_DATE, false, true)
ON CONFLICT DO NOTHING;

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type = ''team'' AND c.scope_id = ''d0000000-0000-0000-0000-000000000002'' AND cm.staff_id = ''aa000000-0000-0000-0000-000000000003''',
  ARRAY['1'], 'An active assignee has a scoped channel membership row');

UPDATE public.staff SET is_active = false, active = false
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type = ''team'' AND c.scope_id = ''d0000000-0000-0000-0000-000000000002'' AND cm.staff_id = ''aa000000-0000-0000-0000-000000000003''',
  ARRAY['0'], 'Staff offboarding removes scoped channel membership');

UPDATE public.staff SET is_active = true, active = true
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.channel_members cm JOIN public.channels c ON c.id = cm.channel_id WHERE c.scope_type = ''team'' AND c.scope_id = ''d0000000-0000-0000-0000-000000000002'' AND cm.staff_id = ''aa000000-0000-0000-0000-000000000003''',
  ARRAY['1'], 'Staff reactivation restores membership for a current assignment');

DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000003'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';


-- TEST GROUP 32: an expired organization assignment cannot receive a mention
-- even if a stale channel_members projection remains.
RESET ROLE;
INSERT INTO public.staff_assignments
  (staff_id, team_id, role_in_dept, start_date, end_date, is_primary, is_active)
VALUES
  ('aa000000-0000-0000-0000-000000000004',
   'd0000000-0000-0000-0000-000000000002',
   'member', CURRENT_DATE - 10, CURRENT_DATE - 1, false, true)
ON CONFLICT DO NOTHING;

INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
SELECT c.id, 'aa000000-0000-0000-0000-000000000004',
       '44444444-4444-4444-4444-444444444444', 'member'
  FROM public.channels c
 WHERE c.scope_type = 'team'
   AND c.scope_id = 'd0000000-0000-0000-0000-000000000002'
ON CONFLICT (channel_id, staff_id) DO UPDATE
  SET user_id = EXCLUDED.user_id;

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SET LOCAL ROLE authenticated;
INSERT INTO public.messages (id, channel_id, sender_id, content, mentions)
SELECT 'f0000000-0000-0000-0000-000000000032',
       c.id,
       'aa000000-0000-0000-0000-000000000001',
       'Mention authorization regression',
       ARRAY['44444444-4444-4444-4444-444444444444'::uuid]
  FROM public.channels c
 WHERE c.scope_type = 'team'
   AND c.scope_id = 'd0000000-0000-0000-0000-000000000002';
RESET ROLE;

SELECT tests.assert_results_eq(
  'SELECT cardinality(mentions) FROM public.messages WHERE id = ''f0000000-0000-0000-0000-000000000032''',
  ARRAY['0'], 'Expired organization assignee is removed from message mentions');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.notifications WHERE data->>''message_id'' = ''f0000000-0000-0000-0000-000000000032''',
  ARRAY['0'], 'Expired organization assignee receives no mention notification');

DELETE FROM public.staff_assignments
 WHERE staff_id = 'aa000000-0000-0000-0000-000000000004'
   AND team_id = 'd0000000-0000-0000-0000-000000000002';

SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
