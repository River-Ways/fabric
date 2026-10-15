-- ===========================================================================
-- NTF-01: notification recipient tenant confinement
-- ===========================================================================
-- `notifications.staff_id` has no foreign key and the RLS policy gates the row
-- on `business_id` only, so a member of business B could address a staff row
-- belonging to business A. The row passed RLS, and `notify_email_channel`
-- resolved the recipient from `staff_id` and queued the email -- letting one
-- tenant send arbitrary text to another tenant's employee over Avenize's
-- verified sending domain.
--
-- `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql` closes it
-- in two layers:
--   layer 1 -- a BEFORE INSERT trigger refuses an authenticated writer whose
--              recipient is not a member of the notification's business;
--   layer 2 -- the email fan-out refuses to queue when the resolved address is
--              not a member of the notification's business (covers trusted
--              no-JWT writers too).
--
-- Groups:
--   1. The cross-tenant spoof is refused and no email is queued.
--   2. A legitimate same-tenant notification still inserts and still queues.
--   3. A trusted (no-JWT) writer is not blocked by layer 1, but layer 2 still
--      refuses to queue an out-of-tenant recipient.
--   4. A same-tenant notification to a DIFFERENT member still works (the guard
--      is about the tenant, not about self-addressing).
--
-- Negative control: `DROP TRIGGER enforce_notification_recipient_tenant_trg ON
-- public.notifications` makes GROUP 1 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/38_notification_recipient_tenant.sql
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

-- An INSERT that must be refused by the guard. Accepts either a hard
-- `insufficient_privilege`/`raise_exception` refusal or a zero-row insert;
-- a persisted row is the failure.
CREATE OR REPLACE FUNCTION tests.assert_insert_refused(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (refused): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- insert persisted % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (no-op): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Fixtures: two businesses, each with an owner, plus a second member of A.
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a1000000-0000-0000-0000-00000000000a', 'ntf-owner-a@t.test'),
    ('a1000000-0000-0000-0000-00000000000b', 'ntf-owner-b@t.test'),
    ('a1000000-0000-0000-0000-00000000000c', 'ntf-member-a@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa10000-0000-0000-0000-00000000000a', 'Ntf Org A'),
    ('aaa10000-0000-0000-0000-00000000000b', 'Ntf Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a1111111-1111-1111-1111-111111111111', 'Ntf Biz A', 'aaa10000-0000-0000-0000-00000000000a'),
    ('a2222222-2222-2222-2222-222222222222', 'Ntf Biz B', 'aaa10000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a1000000-0000-0000-0000-00000000000a', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-00000000000a', 'Owner A', 'ntf-owner-a@t.test', 'owner', 'owner', true, true),
    ('a1000000-0000-0000-0000-00000000000b', 'a2222222-2222-2222-2222-222222222222', 'a1000000-0000-0000-0000-00000000000b', 'Owner B', 'ntf-owner-b@t.test', 'owner', 'owner', true, true),
    ('a1000000-0000-0000-0000-00000000000c', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-00000000000c', 'Member A', 'ntf-member-a@t.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: the cross-tenant spoof is refused and no email is queued.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-00000000000b');

SELECT tests.assert_insert_refused($stmt$
  INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
  VALUES ('a2222222-2222-2222-2222-222222222222', 'a1000000-0000-0000-0000-00000000000a',
          'NTF SPOOF', 'cross-tenant payload', 'payment', 'email')
$stmt$, 'a member of B cannot address a staff row of A');

RESET ROLE;
SELECT tests.assert_true(
  (SELECT count(*) FROM public.email_events WHERE payload->>'title' = 'NTF SPOOF') = 0,
  'no email was queued for the refused cross-tenant notification');

-- ---------------------------------------------------------------------------
-- GROUP 2: a legitimate same-tenant notification still inserts and queues.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-00000000000a');

INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
VALUES ('a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-00000000000a',
        'NTF LEGIT SELF', 'same-tenant', 'meeting', 'email');

RESET ROLE;
SELECT tests.assert_true(
  (SELECT count(*) FROM public.email_events WHERE payload->>'title' = 'NTF LEGIT SELF') = 1,
  'a same-tenant notification still queues its email');

-- ---------------------------------------------------------------------------
-- GROUP 3: a trusted (no-JWT) writer passes layer 1 but layer 2 blocks the
-- out-of-tenant email. This is the defence-in-depth half.
-- ---------------------------------------------------------------------------
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
VALUES ('a2222222-2222-2222-2222-222222222222', 'a1000000-0000-0000-0000-00000000000a',
        'NTF SERVICE MISMATCH', 'trusted writer, wrong tenant', 'payment', 'email');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.notifications WHERE title = 'NTF SERVICE MISMATCH') = 1,
  'a trusted no-JWT writer is not blocked by layer 1');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.email_events WHERE payload->>'title' = 'NTF SERVICE MISMATCH') = 0,
  'layer 2 refuses to queue an out-of-tenant recipient even for a trusted writer');

-- ---------------------------------------------------------------------------
-- GROUP 4: same-tenant notification to a DIFFERENT member still works. The
-- guard is about the tenant boundary, not about self-addressing.
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims', '', false);
DELETE FROM public.notifications WHERE title = 'NTF LEGIT OTHER';
DELETE FROM public.email_events WHERE payload->>'title' = 'NTF LEGIT OTHER';

SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-00000000000a');

INSERT INTO public.notifications (business_id, staff_id, title, body, type, channel)
VALUES ('a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-00000000000c',
        'NTF LEGIT OTHER', 'same tenant, other member', 'task', 'email');

RESET ROLE;
SELECT tests.assert_true(
  (SELECT count(*) FROM public.email_events WHERE payload->>'title' = 'NTF LEGIT OTHER') = 1,
  'a same-tenant notification to another member still queues its email');

ROLLBACK;
