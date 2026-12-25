-- Account deletion request scope, cancellation and no-destructive-delete contract.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_value boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF COALESCE(p_value, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_description;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_rows int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation THEN
      RAISE NOTICE 'ok (denied with error): %', p_description;
      RETURN;
  END;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed % row(s)', p_description, v_rows;
  END IF;
  RAISE NOTICE 'ok (denied): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('77777777-7777-7777-7777-777777777777', 'multi-delete@avenize.test'),
    ('88888888-8888-8888-8888-888888888888', 'owner-d1@biz-d.test'),
    ('99999999-9999-9999-9999-999999999999', 'owner-d2@biz-d.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc00000-0000-0000-0000-000000000001', 'Org C Deletion'),
    ('ddd00000-0000-0000-0000-000000000001', 'Org D Deletion')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'Business C Deletion', 'ccc00000-0000-0000-0000-000000000001'),
    ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'Business D Deletion', 'ddd00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, email, role, employment_type, is_active, active
  ) VALUES
    ('cc000000-0000-0000-0000-000000000001', 'cccccccc-cccc-cccc-cccc-cccccccccccc', '77777777-7777-7777-7777-777777777777', 'Multi Owner C', 'multi-owner-c@biz-c.test', 'owner', 'owner', true, true),
    ('dd000000-0000-0000-0000-000000000001', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '77777777-7777-7777-7777-777777777777', 'Multi Manager D', 'multi-manager-d@biz-d.test', 'manager', 'staff', true, true),
    ('dd000000-0000-0000-0000-000000000002', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '88888888-8888-8888-8888-888888888888', 'Owner D One', 'owner-d1@biz-d.test', 'owner', 'owner', true, true),
    ('dd000000-0000-0000-0000-000000000003', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '99999999-9999-9999-9999-999999999999', 'Owner D Two', 'owner-d2@biz-d.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('77777777-7777-7777-7777-777777777777');

DO $multi_business$
DECLARE
  v_first JSONB;
  v_second JSONB;
  v_cancel JSONB;
  v_request_id UUID;
  v_scope JSONB;
  v_count INT;
BEGIN
  v_first := public.request_account_deletion('multi-business deletion test');
  v_request_id := (v_first->>'request_id')::UUID;
  v_scope := v_first->'scope';

  IF v_first->>'status' <> 'requested' THEN
    RAISE EXCEPTION 'request should start in requested status: %', v_first;
  END IF;
  IF COALESCE((v_scope->>'business_count')::INT, 0) <> 2 THEN
    RAISE EXCEPTION 'all active business memberships must be captured: %', v_scope;
  END IF;
  IF v_scope->'business_ids' <> to_jsonb(ARRAY[
    'cccccccc-cccc-cccc-cccc-cccccccccccc'::UUID,
    'dddddddd-dddd-dddd-dddd-dddddddddddd'::UUID
  ]) THEN
    RAISE EXCEPTION 'business_ids does not contain both memberships: %', v_scope;
  END IF;
  IF v_scope->'sole_owner_business_ids' <> to_jsonb(ARRAY[
    'cccccccc-cccc-cccc-cccc-cccccccccccc'::UUID
  ]) THEN
    RAISE EXCEPTION 'sole-owner scope must identify only Business C: %', v_scope;
  END IF;
  IF v_scope->>'requires_ownership_transfer' <> 'true' THEN
    RAISE EXCEPTION 'ownership transfer must be required for Business C: %', v_scope;
  END IF;
  IF v_scope->>'personal_account_data' <> 'pending_privacy_review' THEN
    RAISE EXCEPTION 'request must not claim data is already scheduled/deleted: %', v_scope;
  END IF;

  v_second := public.request_account_deletion('duplicate request');
  IF (v_second->>'request_id')::UUID <> v_request_id
     OR v_second->>'already_pending' <> 'true' THEN
    RAISE EXCEPTION 'repeated request must return the existing open request: %', v_second;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.account_deletion_requests
  WHERE user_id = '77777777-7777-7777-7777-777777777777';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'only one open request should be recorded, found %', v_count;
  END IF;

  v_cancel := public.cancel_account_deletion();
  IF v_cancel->>'status' <> 'cancelled' THEN
    RAISE EXCEPTION 'requester must be able to withdraw an open request: %', v_cancel;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.account_deletion_requests
    WHERE id = v_request_id AND status = 'cancelled'
  ) THEN
    RAISE EXCEPTION 'withdrawal must persist cancelled status';
  END IF;

  -- Request and withdrawal are non-destructive: auth identity and memberships remain.
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = '77777777-7777-7777-7777-777777777777') THEN
    RAISE EXCEPTION 'request flow must not delete auth.users';
  END IF;
  SELECT count(*) INTO v_count
  FROM public.staff
  WHERE user_id = '77777777-7777-7777-7777-777777777777';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'request flow must not delete staff memberships; found %', v_count;
  END IF;
END
$multi_business$;

-- The requester can read their own request but cannot self-complete it.
SELECT tests.assert_denied(
  'UPDATE public.account_deletion_requests SET status = ''completed'' WHERE user_id = ''77777777-7777-7777-7777-777777777777''',
  'account holder cannot mark their own request completed'
);

-- A user who is not the last owner/admin in any business does not need transfer.
SELECT tests.set_user('88888888-8888-8888-8888-888888888888');
DO $shared_ownership$
DECLARE v_result JSONB;
BEGIN
  v_result := public.request_account_deletion('shared ownership test');
  IF v_result->'scope'->>'requires_ownership_transfer' <> 'false' THEN
    RAISE EXCEPTION 'shared ownership must not be reported as sole ownership: %', v_result->'scope';
  END IF;
  IF v_result->'scope'->'sole_owner_business_ids' <> '[]'::JSONB THEN
    RAISE EXCEPTION 'shared ownership must have no sole-owner businesses: %', v_result->'scope';
  END IF;
END
$shared_ownership$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '{}', false);
DO $unauthenticated$
BEGIN
  PERFORM public.request_account_deletion('must fail');
  RAISE EXCEPTION 'unauthenticated deletion request unexpectedly succeeded';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: unauthenticated deletion request is rejected';
END
$unauthenticated$;

ROLLBACK;
