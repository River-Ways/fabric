-- ===========================================================================
-- Copilot conversation confidentiality (the NTF-01 read class, second surface)
-- ===========================================================================
-- `copilot_messages` is a user's private "Ask Avenize" conversation. The row
-- carries `user_id` (the staff USER who asked) and the answer is grounded in
-- that business's governed data, so the CONTENT can quote financial and people
-- figures a plain colleague has no reason to read.
--
-- The original policy was business-wide:
--
--   copilot_messages_business_select FOR SELECT
--     USING (business_id IN (SELECT business_id FROM public.get_current_staff()))
--
-- so every member of the business could read every colleague's conversation.
-- The client (`AskAvenize.tsx`) already filters `.eq('user_id', staff.user_id)`
-- -- it asks for its own rows -- but the boundary was not enforced.
--
-- `zzzzzzzzzzzzzzzzzzzzzzzzz_copilot_message_read_confidentiality.sql` scopes
-- SELECT to the caller's own rows. Only the `ask-avenize` edge function writes
-- (service role, bypasses RLS) and it always stamps the authenticated caller's
-- `user_id`, so no legitimate writer is broken.
--
-- Groups:
--   1. The author reads their own conversation; a colleague does not.
--   2. The colleague still reads their OWN conversation (isolation is not
--      "everyone sees nothing").
--   3. The client's exact query (`.eq('user_id', ...)`) is unaffected.
--   4. An owner -- the most privileged business role -- still cannot read a
--      colleague's private conversation.
--   5. A third member sees only their own rows.
--
-- Negative control: restoring the wide `copilot_messages_business_select` policy
-- makes GROUP 1/2/4/5 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/43_copilot_read_confidentiality.sql
-- ===========================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Fixture: one business with an owner, a plain staff member and a manager.
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-00000000000a', 'cp-owner@t.test'),
    ('e1000000-0000-0000-0000-00000000000b', 'cp-peer@t.test'),
    ('e1000000-0000-0000-0000-00000000000c', 'cp-mgr@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee10000-0000-0000-0000-00000000000a', 'CP Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('e1111111-1111-1111-1111-111111111111', 'CP Biz', 'eee10000-0000-0000-0000-00000000000a')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('e1000000-0000-0000-0000-00000000000a', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-00000000000a', 'CP Owner', 'cp-owner@t.test', 'owner', 'owner', true, true),
    ('e1000000-0000-0000-0000-00000000000b', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-00000000000b', 'CP Peer', 'cp-peer@t.test', 'staff', 'staff', true, true),
    ('e1000000-0000-0000-0000-00000000000c', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-00000000000c', 'CP Manager', 'cp-mgr@t.test', 'manager', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- The edge function writes with the service role; seed the log directly.
SELECT set_config('request.jwt.claims', '', false);
DELETE FROM public.copilot_messages WHERE content LIKE 'CP CONFIDENTIAL%' OR content LIKE 'CP OWN%';

INSERT INTO public.copilot_messages (business_id, user_id, role, content, provider, sources) VALUES
  ('e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-00000000000a', 'user',
   'CP CONFIDENTIAL owner question about payroll', 'deterministic', '{}'),
  ('e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-00000000000b', 'user',
   'CP OWN peer question', 'deterministic', '{}');

-- ---------------------------------------------------------------------------
-- GROUP 1: the author reads their own conversation; the colleague does not.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-00000000000a');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages WHERE content LIKE 'CP CONFIDENTIAL%') = 1,
  'the author reads their own copilot conversation');

SELECT tests.set_user('e1000000-0000-0000-0000-00000000000b');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages WHERE content LIKE 'CP CONFIDENTIAL%') = 0,
  'a colleague cannot read another member''s copilot conversation');

-- ---------------------------------------------------------------------------
-- GROUP 2: the colleague still reads their OWN conversation.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages WHERE content LIKE 'CP OWN%') = 1,
  'a colleague still reads their own copilot conversation');

-- ---------------------------------------------------------------------------
-- GROUP 3: the client's exact query is unaffected.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages
    WHERE user_id = 'e1000000-0000-0000-0000-00000000000b') = 1,
  'the Ask Avenize history query returns the caller''s own rows');

-- ---------------------------------------------------------------------------
-- GROUP 4: even the owner cannot read a colleague's private conversation.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e1000000-0000-0000-0000-00000000000a');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages WHERE content LIKE 'CP OWN%') = 0,
  'an owner cannot read a colleague''s private copilot conversation');

-- ---------------------------------------------------------------------------
-- GROUP 5: a third member (manager) sees only their own rows.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('e1000000-0000-0000-0000-00000000000c');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.copilot_messages
    WHERE content LIKE 'CP CONFIDENTIAL%' OR content LIKE 'CP OWN%') = 0,
  'an uninvolved member sees no other member''s copilot conversation');

ROLLBACK;
