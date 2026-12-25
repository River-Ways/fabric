-- Regression for account-deletion eligibility: do not delete the last owner,
-- and do not strand ordinary staff or an owner who has another active owner.
BEGIN;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES
    ('d8000000-0000-4000-8000-000000000001', 'Deletion Multi-owner Org'),
    ('d8000000-0000-4000-8000-000000000002', 'Deletion Sole-owner Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('d8000000-0000-4000-8000-000000000003', 'Deletion Multi-owner Business', 'd8000000-0000-4000-8000-000000000001'),
    ('d8000000-0000-4000-8000-000000000004', 'Deletion Sole-owner Business', 'd8000000-0000-4000-8000-000000000002')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    ('d8000000-0000-4000-8000-000000000005', 'deletion.staff@probe.test', '{"full_name":"Deletion Staff"}'::jsonb),
    ('d8000000-0000-4000-8000-000000000006', 'deletion.owner.one@probe.test', '{"full_name":"Deletion Owner One"}'::jsonb),
    ('d8000000-0000-4000-8000-000000000007', 'deletion.owner.two@probe.test', '{"full_name":"Deletion Owner Two"}'::jsonb),
    ('d8000000-0000-4000-8000-000000000008', 'deletion.sole.owner@probe.test', '{"full_name":"Deletion Sole Owner"}'::jsonb),
    ('d8000000-0000-4000-8000-000000000013', 'deletion.orphan@probe.test', '{"full_name":"Deletion Orphan"}'::jsonb)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('d8000000-0000-4000-8000-000000000009', 'd8000000-0000-4000-8000-000000000003',
     'd8000000-0000-4000-8000-000000000005', 'Deletion Staff', 'Deletion Staff', 'deletion.staff@probe.test', 'staff', 'staff', true, true),
    ('d8000000-0000-4000-8000-000000000010', 'd8000000-0000-4000-8000-000000000003',
     'd8000000-0000-4000-8000-000000000006', 'Deletion Owner One', 'Deletion Owner One', 'deletion.owner.one@probe.test', 'owner', 'owner', true, true),
    ('d8000000-0000-4000-8000-000000000011', 'd8000000-0000-4000-8000-000000000003',
     'd8000000-0000-4000-8000-000000000007', 'Deletion Owner Two', 'Deletion Owner Two', 'deletion.owner.two@probe.test', 'owner', 'owner', true, true),
    ('d8000000-0000-4000-8000-000000000012', 'd8000000-0000-4000-8000-000000000004',
     'd8000000-0000-4000-8000-000000000008', 'Deletion Sole Owner', 'Deletion Sole Owner', 'deletion.sole.owner@probe.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_data_retention_policies
    (organization_id, retention_days, deletion_grace_days, export_window_days, processing_enabled)
  VALUES
    ('d8000000-0000-4000-8000-000000000001', 3650, 0, 30, true),
    ('d8000000-0000-4000-8000-000000000002', 3650, 0, 30, true)
  ON CONFLICT (organization_id) DO UPDATE
    SET deletion_grace_days = 0, processing_enabled = true;
END
$fixture$;

-- Ordinary staff request: another active owner exists, but the requester is
-- not an owner and must not be blocked by the ownership-transfer safeguard.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"d8000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
SELECT public.request_account_deletion('CI ordinary staff eligibility');

-- Owner with another active owner: safe to remove this identity.
SELECT set_config('request.jwt.claims',
  '{"sub":"d8000000-0000-4000-8000-000000000006","role":"authenticated"}', true);
SELECT public.request_account_deletion('CI multi-owner eligibility');

-- Sole owner: request is valid, but automated deletion must be deferred until
-- an ownership transfer is completed.
SELECT set_config('request.jwt.claims',
  '{"sub":"d8000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
SELECT public.request_account_deletion('CI sole-owner safeguard');

-- Account without any business membership must be accepted but explicitly
-- classified for manual review; no processor may infer a retention policy.
SELECT set_config('request.jwt.claims',
  '{"sub":"d8000000-0000-4000-8000-000000000013","role":"authenticated"}', true);
SELECT public.request_account_deletion('CI unlinked account manual review');

RESET ROLE;

DO $scope$
DECLARE
  v_scope jsonb;
BEGIN
  SELECT scope INTO v_scope FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000005';
  IF COALESCE((v_scope->>'requires_ownership_transfer')::boolean, true) IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff was incorrectly marked as requiring ownership transfer';
  END IF;

  SELECT scope INTO v_scope FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000006';
  IF COALESCE((v_scope->>'requires_ownership_transfer')::boolean, true) IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: owner with another active owner was incorrectly blocked';
  END IF;

  SELECT scope INTO v_scope FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000008';
  IF COALESCE((v_scope->>'requires_ownership_transfer')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: sole owner was not marked for ownership transfer';
  END IF;

  SELECT scope INTO v_scope FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000013';
  IF COALESCE((v_scope->>'manual_review_required')::boolean, false) IS NOT TRUE
     OR v_scope->>'personal_account_data' IS DISTINCT FROM 'manual_review_required' THEN
    RAISE EXCEPTION 'TEST FAIL: unlinked account was not classified for manual privacy review';
  END IF;
END
$scope$;

DO $retention$
DECLARE
  v_staff_request uuid;
  v_multi_owner_request uuid;
  v_sole_owner_request uuid;
  v_eligible boolean;
BEGIN
  SELECT id INTO v_staff_request FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000005';
  SELECT id INTO v_multi_owner_request FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000006';
  SELECT id INTO v_sole_owner_request FROM public.account_deletion_requests
  WHERE user_id = 'd8000000-0000-4000-8000-000000000008';

  SELECT eligible INTO v_eligible FROM public.account_deletion_retention_check(v_staff_request);
  IF v_eligible IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff request was not retention-eligible';
  END IF;
  SELECT eligible INTO v_eligible FROM public.account_deletion_retention_check(v_multi_owner_request);
  IF v_eligible IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: owner with another active owner was not retention-eligible';
  END IF;
  SELECT eligible INTO v_eligible FROM public.account_deletion_retention_check(v_sole_owner_request);
  IF v_eligible IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: sole-owner request was incorrectly marked retention-eligible';
  END IF;
  SELECT eligible INTO v_eligible
  FROM public.account_deletion_retention_check((
    SELECT id FROM public.account_deletion_requests
    WHERE user_id = 'd8000000-0000-4000-8000-000000000013'
  ));
  IF v_eligible IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: unlinked account was incorrectly marked retention-eligible';
  END IF;
END
$retention$;

-- Only ordinary staff and the owner with a surviving co-owner may be claimed.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
DO $claim$
DECLARE
  v_claimed uuid[];
BEGIN
  SELECT array_agg(user_id) INTO v_claimed
  FROM public.claim_account_deletion_requests(10);

  IF NOT ('d8000000-0000-4000-8000-000000000005'::uuid = ANY(COALESCE(v_claimed, ARRAY[]::uuid[]))) THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff deletion request was not claimed';
  END IF;
  IF NOT ('d8000000-0000-4000-8000-000000000006'::uuid = ANY(COALESCE(v_claimed, ARRAY[]::uuid[]))) THEN
    RAISE EXCEPTION 'TEST FAIL: multi-owner deletion request was not claimed';
  END IF;
  IF 'd8000000-0000-4000-8000-000000000008'::uuid = ANY(COALESCE(v_claimed, ARRAY[]::uuid[])) THEN
    RAISE EXCEPTION 'TEST FAIL: sole-owner deletion request was claimed';
  END IF;
  IF 'd8000000-0000-4000-8000-000000000013'::uuid = ANY(COALESCE(v_claimed, ARRAY[]::uuid[])) THEN
    RAISE EXCEPTION 'TEST FAIL: unlinked account deletion request was claimed';
  END IF;
END
$claim$;

RESET ROLE;

DO $states$
BEGIN
  IF (SELECT status FROM public.account_deletion_requests WHERE user_id = 'd8000000-0000-4000-8000-000000000008') <> 'requested' THEN
    RAISE EXCEPTION 'TEST FAIL: sole-owner request left requested state without ownership transfer';
  END IF;
  IF (SELECT status FROM public.account_deletion_requests WHERE user_id = 'd8000000-0000-4000-8000-000000000013') <> 'requested' THEN
    RAISE EXCEPTION 'TEST FAIL: unlinked manual-review request left requested state';
  END IF;
  IF (SELECT count(*) FROM public.account_deletion_requests WHERE user_id IN (
    'd8000000-0000-4000-8000-000000000005',
    'd8000000-0000-4000-8000-000000000006'
  ) AND status = 'in_review') <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: eligible requests were not claimed into in_review';
  END IF;
END
$states$;

ROLLBACK;
