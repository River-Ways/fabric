-- ===========================================================================
-- CS-02: customer-success action ownership and completion evidence
-- ===========================================================================
-- Verifies tenant-linked assignment and the database-enforced closure record.
--   1. A tenant member can create an owned, due-dated action for their account.
--   2. A transition to done without outcome/customer-update evidence is refused.
--   3. A completion actor from another tenant is refused.
--   4. A valid closure records outcome, actor, timestamp and customer-update method.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_customer_success_action_closure.sql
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

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_expected_state text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_state text;
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state = p_expected_state THEN
      RAISE NOTICE 'ok (SQLSTATE %): %', v_state, p_description;
      RETURN;
    END IF;
    RAISE EXCEPTION 'TEST FAIL: % -- expected SQLSTATE %, got %', p_description, p_expected_state, v_state;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement unexpectedly succeeded', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a9100000-0000-0000-0000-00000000000a', 'cs-owner-a@t.test'),
    ('a9100000-0000-0000-0000-00000000000b', 'cs-owner-b@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a9910000-0000-0000-0000-00000000000a', 'CS Org A'),
    ('a9910000-0000-0000-0000-00000000000b', 'CS Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a9110000-1111-1111-1111-111111111111', 'CS Biz A', 'a9910000-0000-0000-0000-00000000000a'),
    ('a9220000-2222-2222-2222-222222222222', 'CS Biz B', 'a9910000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a9100000-0000-0000-0000-00000000000a', 'a9110000-1111-1111-1111-111111111111', 'a9100000-0000-0000-0000-00000000000a', 'CS Owner A', 'cs-owner-a@t.test', 'owner', 'owner', true, true),
    ('a9100000-0000-0000-0000-00000000000b', 'a9220000-2222-2222-2222-222222222222', 'a9100000-0000-0000-0000-00000000000b', 'CS Owner B', 'cs-owner-b@t.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.contacts (id, business_id, name, email) VALUES
    ('a9100000-0000-0000-0000-00000000000c', 'a9110000-1111-1111-1111-111111111111', 'CS Customer A', 'cs-customer-a@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.customer_success_accounts (
    id, business_id, contact_id, owner_id, health_score, health_status, lifecycle_stage
  ) VALUES (
    'a9100000-0000-0000-0000-00000000000d',
    'a9110000-1111-1111-1111-111111111111',
    'a9100000-0000-0000-0000-00000000000c',
    'a9100000-0000-0000-0000-00000000000a',
    NULL, 'not_assessed', 'onboarding'
  ) ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9100000-0000-0000-0000-00000000000a');

SELECT tests.assert_raises($sql$
  INSERT INTO public.customer_success_actions (
    business_id, success_account_id, action_type, title, status
  ) VALUES (
    'a9110000-1111-1111-1111-111111111111',
    'a9100000-0000-0000-0000-00000000000d',
    'check_in', 'Unowned follow-up', 'open'
  )
$sql$, '23514', 'new customer follow-ups require an owner and due date');

INSERT INTO public.customer_success_actions (
  id, business_id, success_account_id, action_type, title, owner_id, due_at, status
) VALUES (
  'a9100000-0000-0000-0000-00000000000e',
  'a9110000-1111-1111-1111-111111111111',
  'a9100000-0000-0000-0000-00000000000d',
  'check_in', 'CS follow-up test', 'a9100000-0000-0000-0000-00000000000a',
  now() + interval '1 day', 'open'
);

SELECT tests.assert_raises($sql$
  UPDATE public.customer_success_actions
  SET status = 'done', completed_at = now()
  WHERE id = 'a9100000-0000-0000-0000-00000000000e'
$sql$, '23514', 'cannot close an action without outcome and customer-update decision');

SELECT tests.assert_raises($sql$
  UPDATE public.customer_success_actions
  SET status = 'done', completed_at = now(),
      completed_by = 'a9100000-0000-0000-0000-00000000000b',
      completion_note = 'Attempted cross-tenant completion',
      customer_update_status = 'not_required'
  WHERE id = 'a9100000-0000-0000-0000-00000000000e'
$sql$, '42501', 'completion actor must belong to the action business');

UPDATE public.customer_success_actions
SET status = 'done',
    completed_at = '2000-01-01T00:00:00Z',
    completed_by = 'a9100000-0000-0000-0000-00000000000a',
    completion_note = 'Customer confirmed the onboarding step is complete.',
    customer_update_status = 'updated',
    customer_updated_at = '2000-01-01T00:00:00Z',
    customer_update_channel = 'email'
WHERE id = 'a9100000-0000-0000-0000-00000000000e'
  AND business_id = 'a9110000-1111-1111-1111-111111111111';

SELECT tests.assert_raises($sql$
  UPDATE public.customer_success_actions
  SET completion_note = NULL
  WHERE id = 'a9100000-0000-0000-0000-00000000000e'
$sql$, '23514', 'completed action outcome cannot be erased');

RESET ROLE;

SELECT tests.assert_true(
  (SELECT status = 'done'
          AND completed_by = 'a9100000-0000-0000-0000-00000000000a'
          AND NULLIF(BTRIM(completion_note), '') IS NOT NULL
          AND customer_update_status = 'updated'
          AND customer_updated_at > now() - interval '1 minute'
          AND completed_at > now() - interval '1 minute'
          AND customer_update_channel = 'email'
   FROM public.customer_success_actions
   WHERE id = 'a9100000-0000-0000-0000-00000000000e'),
  'valid action closure persists outcome, staff actor and customer-update attestation');

ROLLBACK;
