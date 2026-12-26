-- Requisition requester transition authorization.
-- Owner A may submit/resubmit only their own records in business A.
-- Cross-business IDs, non-requester ownership and mass-assignment keys are denied.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('ac100000-0000-0000-0000-000000000001', 'req-owner-a@example.test'),
  ('ac100000-0000-0000-0000-000000000002', 'req-owner-b@example.test'),
  ('ac100000-0000-0000-0000-000000000003', 'req-staff-a@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('ac200000-0000-0000-0000-000000000001', 'Requisition org A'),
  ('ac200000-0000-0000-0000-000000000002', 'Requisition org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('ac300000-0000-0000-0000-000000000001', 'Requisition business A', 'ac200000-0000-0000-0000-000000000001'),
  ('ac300000-0000-0000-0000-000000000002', 'Requisition business B', 'ac200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('ac400000-0000-0000-0000-000000000001', 'ac300000-0000-0000-0000-000000000001', 'ac100000-0000-0000-0000-000000000001', 'req-owner-a@example.test', 'Requester A', 'Requester A', 'owner', 'owner', true, true),
  ('ac400000-0000-0000-0000-000000000002', 'ac300000-0000-0000-0000-000000000002', 'ac100000-0000-0000-0000-000000000002', 'req-owner-b@example.test', 'Requester B', 'Requester B', 'owner', 'owner', true, true),
  ('ac400000-0000-0000-0000-000000000003', 'ac300000-0000-0000-0000-000000000001', 'ac100000-0000-0000-0000-000000000003', 'req-staff-a@example.test', 'Staff A', 'Staff A', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.requisitions (id, business_id, requester_id, title, amount, status)
VALUES
  ('ac500000-0000-0000-0000-000000000001', 'ac300000-0000-0000-0000-000000000001', 'ac400000-0000-0000-0000-000000000001', 'A draft', 100, 'draft'),
  ('ac500000-0000-0000-0000-000000000002', 'ac300000-0000-0000-0000-000000000002', 'ac400000-0000-0000-0000-000000000002', 'B draft', 200, 'draft'),
  ('ac500000-0000-0000-0000-000000000003', 'ac300000-0000-0000-0000-000000000001', 'ac400000-0000-0000-0000-000000000001', 'A denied', 150, 'denied'),
  ('ac500000-0000-0000-0000-000000000004', 'ac300000-0000-0000-0000-000000000002', 'ac400000-0000-0000-0000-000000000002', 'B denied', 250, 'denied')
ON CONFLICT (id) DO NOTHING;

-- The requester can submit their own draft.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"ac100000-0000-0000-0000-000000000001","role":"authenticated"}', false);
SELECT public.submit_requisition('ac500000-0000-0000-0000-000000000001');

-- The same requester cannot submit a different tenant's draft.
DO $cross_submit$
BEGIN
  BEGIN
    PERFORM public.submit_requisition('ac500000-0000-0000-0000-000000000002');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business submit denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: cross-business submit was allowed';
END
$cross_submit$;

-- A caller cannot use resubmit to assign workflow state or tenant identity.
DO $mass_assignment$
BEGIN
  BEGIN
    PERFORM public.resubmit_requisition(
      'ac500000-0000-0000-0000-000000000003',
      '{"status":"approved","business_id":"ac300000-0000-0000-0000-000000000002"}'::jsonb
    );
  EXCEPTION WHEN SQLSTATE '22023' THEN
    RAISE NOTICE 'PASS: resubmit rejects non-allowlisted fields';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: resubmit accepted mass-assignment fields';
END
$mass_assignment$;

-- A different member of the same business cannot resubmit another requester's record.
SELECT set_config('request.jwt.claims',
  '{"sub":"ac100000-0000-0000-0000-000000000003","role":"authenticated"}', false);
DO $wrong_requester$
BEGIN
  BEGIN
    PERFORM public.resubmit_requisition('ac500000-0000-0000-0000-000000000003', NULL);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: same-business non-requester denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: same-business non-requester resubmitted another member''s request';
END
$wrong_requester$;

SELECT set_config('request.jwt.claims',
  '{"sub":"ac100000-0000-0000-0000-000000000001","role":"authenticated"}', false);

-- The requester can resubmit their own denied requisition with allowlisted edits.
SELECT public.resubmit_requisition(
  'ac500000-0000-0000-0000-000000000003',
  '{"title":"A corrected request","amount":175,"reason":"Updated justification"}'::jsonb
);

-- The same requester cannot resubmit another tenant's denied requisition.
DO $cross_resubmit$
BEGIN
  BEGIN
    PERFORM public.resubmit_requisition('ac500000-0000-0000-0000-000000000004', NULL);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business resubmit denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: cross-business resubmit was allowed';
END
$cross_resubmit$;

-- Anonymous execution is removed from both requester transition RPCs.
RESET ROLE;
DO $privileges$
BEGIN
  IF has_function_privilege('anon', 'public.submit_requisition(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute submit_requisition';
  END IF;
  IF has_function_privilege('anon', 'public.resubmit_requisition(uuid,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute resubmit_requisition';
  END IF;
  RAISE NOTICE 'PASS: anonymous execute revoked';
END
$privileges$;

-- Read back persisted state: permitted records transitioned, denied attempts did not.
DO $verify$
BEGIN
  IF (SELECT status FROM public.requisitions WHERE id='ac500000-0000-0000-0000-000000000001') <> 'pending_approval' THEN
    RAISE EXCEPTION 'FAIL: own draft did not transition to pending_approval';
  END IF;
  IF (SELECT status FROM public.requisitions WHERE id='ac500000-0000-0000-0000-000000000002') <> 'draft' THEN
    RAISE EXCEPTION 'FAIL: cross-tenant draft changed';
  END IF;
  IF (SELECT status FROM public.requisitions WHERE id='ac500000-0000-0000-0000-000000000003') <> 'pending_approval' THEN
    RAISE EXCEPTION 'FAIL: own denied requisition did not resubmit';
  END IF;
  IF (SELECT title FROM public.requisitions WHERE id='ac500000-0000-0000-0000-000000000003') <> 'A corrected request' THEN
    RAISE EXCEPTION 'FAIL: allowlisted title update was not persisted';
  END IF;
  IF (SELECT status FROM public.requisitions WHERE id='ac500000-0000-0000-0000-000000000004') <> 'denied' THEN
    RAISE EXCEPTION 'FAIL: cross-tenant denied requisition changed';
  END IF;
  RAISE NOTICE 'PASS: requester transitions persisted only for authorized rows';
END
$verify$;

ROLLBACK;
