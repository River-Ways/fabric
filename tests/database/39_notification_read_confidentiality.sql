-- ===========================================================================
-- NTF-01 (read side): notification content confidentiality
-- ===========================================================================
-- `notifications_member_manage` was a single FOR ALL policy whose USING clause
-- also matched `business_id IN (SELECT s.business_id FROM get_current_staff())`,
-- so EVERY notification in a business was readable by every member of it. A
-- notification addressed to one person -- a payroll or disciplinary notice, an
-- intelligence alert about a restricted record -- was readable by any colleague,
-- and the app's own bell query (`.or('staff_id.eq.X,business_id.eq.Y')`) was
-- written to match, so the leak was reachable from the UI.
--
-- `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_read_confidentiality.sql` splits the
-- policy per command: SELECT/UPDATE/DELETE are recipient-scoped, INSERT stays
-- business-scoped so the meeting-invite path can still address a colleague (the
-- recipient tenant guard from the write-side fix runs first).
--
-- Groups:
--   1. The recipient reads their own notification; a colleague does not.
--   2. The bell's exact query returns nothing for the colleague.
--   3. The colleague still reads a notification addressed TO them (the fix is
--      about the recipient, not about self-addressing).
--   4. A colleague cannot UPDATE another member's notification; the recipient
--      can.
--   5. A colleague-addressed INSERT still works (write stays business-scoped).
--
-- Negative control: restoring the wide `notifications_member_manage` policy
-- makes GROUP 1/2/4 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/39_notification_read_confidentiality.sql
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

-- Fixture: one business with an owner and a plain staff member.
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('d1000000-0000-0000-0000-00000000000a', 'rc-owner@t.test'),
    ('d1000000-0000-0000-0000-00000000000c', 'rc-staff@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ddd10000-0000-0000-0000-00000000000a', 'RC Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('d1111111-1111-1111-1111-111111111111', 'RC Biz', 'ddd10000-0000-0000-0000-00000000000a')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('d1000000-0000-0000-0000-00000000000a', 'd1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-00000000000a', 'RC Owner', 'rc-owner@t.test', 'owner', 'owner', true, true),
    ('d1000000-0000-0000-0000-00000000000c', 'd1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-00000000000c', 'RC Staff', 'rc-staff@t.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- The owner addresses a confidential notification to THEMSELVES, and a normal
-- meeting invite to the colleague.
SELECT set_config('request.jwt.claims', '', false);
DELETE FROM public.notifications WHERE title IN ('RC CONFIDENTIAL', 'RC FOR STAFF', 'RC SECOND INVITE');

SELECT tests.set_user('d1000000-0000-0000-0000-00000000000a');
INSERT INTO public.notifications (business_id, staff_id, user_id, title, body, type, channel)
VALUES ('d1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-00000000000a', 'd1000000-0000-0000-0000-00000000000a',
        'RC CONFIDENTIAL', 'restricted HR content', 'payment', 'in_app');
INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
VALUES ('d1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-00000000000c',
        'RC FOR STAFF', 'meeting invite', 'meeting', 'in_app');

-- ---------------------------------------------------------------------------
-- GROUP 1: the recipient reads their own; the colleague does not.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('d1000000-0000-0000-0000-00000000000a');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC CONFIDENTIAL') = 1,
  'the addressed recipient reads their own confidential notification');

SELECT tests.set_user('d1000000-0000-0000-0000-00000000000c');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC CONFIDENTIAL') = 0,
  'a colleague cannot read a notification addressed to another member');

-- ---------------------------------------------------------------------------
-- GROUP 2: the bell's exact query returns nothing for the colleague.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications
    WHERE (staff_id = (SELECT id FROM public.get_current_staff())
           OR user_id = (SELECT user_id FROM public.staff
                          WHERE id = (SELECT id FROM public.get_current_staff())))
      AND title = 'RC CONFIDENTIAL') = 0,
  'the notification bell query does not surface a colleague''s notification');

-- ---------------------------------------------------------------------------
-- GROUP 3: the colleague still reads a notification addressed TO them.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC FOR STAFF') = 1,
  'a colleague still reads a notification addressed to them');

-- ---------------------------------------------------------------------------
-- GROUP 4: update boundary.
-- ---------------------------------------------------------------------------
UPDATE public.notifications SET is_read = true WHERE title = 'RC CONFIDENTIAL';
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC CONFIDENTIAL' AND is_read = true) = 0,
  'a colleague cannot mark another member''s notification as read');

SELECT tests.set_user('d1000000-0000-0000-0000-00000000000a');
UPDATE public.notifications SET is_read = true WHERE title = 'RC CONFIDENTIAL';
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC CONFIDENTIAL' AND is_read = true) = 1,
  'the addressed recipient can mark their own notification as read');

-- ---------------------------------------------------------------------------
-- GROUP 5: a colleague-addressed INSERT still works (write stays business-scoped,
-- so the meeting-invite path is unaffected).
-- ---------------------------------------------------------------------------
INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
VALUES ('d1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-00000000000c',
        'RC SECOND INVITE', 'x', 'meeting', 'in_app');

-- The insert must be visible to its recipient. The owner cannot see it (that is
-- the point of the fix), so assert from the colleague's side.
SELECT tests.set_user('d1000000-0000-0000-0000-00000000000c');
SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'RC SECOND INVITE') = 1,
  'a colleague-addressed notification can still be created and reaches its recipient');

ROLLBACK;
