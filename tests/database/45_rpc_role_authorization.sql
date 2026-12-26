-- ===========================================================================
-- SECURITY DEFINER RPC role authorization regression
-- ===========================================================================
-- Membership is not sufficient for every sensitive operation. This suite
-- proves the role closure distinguishes an ordinary member from an owner/admin
-- and does not allow an authenticated caller to inspect another member's
-- authority or operate on a sibling business.
--
-- Run after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_rpc_role_authorization.sql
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

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege OR raise_exception THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Two unrelated tenants. Staff A is an ordinary member; Owner A and Owner B
-- are business owners. All identifiers are synthetic and transaction-scoped.
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a4500000-0000-0000-0000-000000000001', 'owner-a@role.test'),
    ('a4500000-0000-0000-0000-000000000003', 'staff-a@role.test'),
    ('b4500000-0000-0000-0000-000000000002', 'owner-b@role.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa45000-0000-0000-0000-000000000001', 'Org A Role Test'),
    ('bbb45000-0000-0000-0000-000000000001', 'Org B Role Test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a4511111-1111-1111-1111-111111111111', 'Business A Role Test', 'aaa45000-0000-0000-0000-000000000001'),
    ('b4511111-1111-1111-1111-111111111111', 'Business B Role Test', 'bbb45000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind, is_active, active)
  VALUES
    ('a4500000-0000-0000-0000-000000000001', 'a4511111-1111-1111-1111-111111111111', 'a4500000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@role.test', 'owner', 'owner', true, true),
    ('a4500000-0000-0000-0000-000000000003', 'a4511111-1111-1111-1111-111111111111', 'a4500000-0000-0000-0000-000000000003', 'Staff A', 'staff-a@role.test', 'staff', 'staff', true, true),
    ('b4500000-0000-0000-0000-000000000002', 'b4511111-1111-1111-1111-111111111111', 'b4500000-0000-0000-0000-000000000002', 'Owner B', 'owner-b@role.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- GROUP 1: ordinary members may inspect only their own approval authority.
SELECT tests.set_user('a4500000-0000-0000-0000-000000000003');
SELECT tests.assert_call_ok(
  'SELECT * FROM public.can_approve(''a4511111-1111-1111-1111-111111111111'', ''a4500000-0000-0000-0000-000000000003'', ''invoice'', 100)',
  'ordinary member may inspect their own approval authority');
SELECT tests.assert_call_denied(
  'SELECT * FROM public.can_approve(''a4511111-1111-1111-1111-111111111111'', ''a4500000-0000-0000-0000-000000000001'', ''invoice'', 100)',
  'ordinary member cannot inspect another staff member approval authority');

-- GROUP 2: owner/admin can inspect authority inside their own business, but
-- cannot use the same privilege to inspect another tenant.
SELECT tests.set_user('a4500000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT * FROM public.can_approve(''a4511111-1111-1111-1111-111111111111'', ''a4500000-0000-0000-0000-000000000003'', ''invoice'', 100)',
  'owner may inspect a staff member approval authority in their business');
SELECT tests.assert_call_denied(
  'SELECT * FROM public.can_approve(''b4511111-1111-1111-1111-111111111111'', ''b4500000-0000-0000-0000-000000000002'', ''invoice'', 100)',
  'owner of business A cannot inspect business B approval authority');

-- GROUP 3: subscription cancellation is an owner/admin operation. The owner
-- positive control is rolled back with the test transaction.
SELECT tests.set_user('a4500000-0000-0000-0000-000000000003');
SELECT tests.assert_call_denied(
  'SELECT public.cancel_subscription(''a4511111-1111-1111-1111-111111111111'', true)',
  'ordinary member cannot cancel the business subscription');

SELECT tests.set_user('a4500000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT public.cancel_subscription(''a4511111-1111-1111-1111-111111111111'', true)',
  'business owner can invoke subscription cancellation');

-- GROUP 4: invitation creation requires owner/admin/manager, not mere
-- membership. This denied call must not create an invitation.
SELECT tests.set_user('a4500000-0000-0000-0000-000000000003');
SELECT tests.assert_call_denied(
  'SELECT * FROM public.create_invite(''new-member@role.test'', ''staff'', ''staff'', ''a4511111-1111-1111-1111-111111111111'', 7)',
  'ordinary member cannot create a staff invitation');

SELECT tests.assert_true(
  NOT EXISTS (
    SELECT 1 FROM public.staff_invitations
    WHERE business_id = 'a4511111-1111-1111-1111-111111111111'
      AND email = 'new-member@role.test'
  ),
  'denied invitation attempt created no invitation row');

RESET ROLE;
ROLLBACK;
