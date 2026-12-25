-- Time-off approval RPCs must require an authorized approver in the same
-- business and must never allow self-approval.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('b3100000-0000-0000-0000-000000000001', 'leave-manager-a@example.test'),
  ('b3100000-0000-0000-0000-000000000002', 'leave-staff-a@example.test'),
  ('b3100000-0000-0000-0000-000000000003', 'leave-staff-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('b3200000-0000-0000-0000-000000000001', 'Leave org A'),
  ('b3200000-0000-0000-0000-000000000002', 'Leave org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('b3300000-0000-0000-0000-000000000001', 'Leave business A', 'b3200000-0000-0000-0000-000000000001'),
  ('b3300000-0000-0000-0000-000000000002', 'Leave business B', 'b3200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('b3400000-0000-0000-0000-000000000001', 'b3300000-0000-0000-0000-000000000001', 'b3100000-0000-0000-0000-000000000001', 'leave-manager-a@example.test', 'Leave Manager A', 'Leave Manager A', 'manager', 'manager', true, true),
  ('b3400000-0000-0000-0000-000000000002', 'b3300000-0000-0000-0000-000000000001', 'b3100000-0000-0000-0000-000000000002', 'leave-staff-a@example.test', 'Leave Staff A', 'Leave Staff A', 'staff', 'staff', true, true),
  ('b3400000-0000-0000-0000-000000000003', 'b3300000-0000-0000-0000-000000000002', 'b3100000-0000-0000-0000-000000000003', 'leave-staff-b@example.test', 'Leave Staff B', 'Leave Staff B', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.time_off_requests (id, business_id, staff_id, leave_type, start_date, end_date, total_days, reason, status)
VALUES
  ('b3500000-0000-0000-0000-000000000001', 'b3300000-0000-0000-0000-000000000001', 'b3400000-0000-0000-0000-000000000002', 'vacation', DATE '2027-01-05', DATE '2027-01-06', 2, 'A staff request to approve', 'pending'),
  ('b3500000-0000-0000-0000-000000000002', 'b3300000-0000-0000-0000-000000000002', 'b3400000-0000-0000-0000-000000000003', 'vacation', DATE '2027-01-05', DATE '2027-01-06', 2, 'Foreign business request', 'pending'),
  ('b3500000-0000-0000-0000-000000000003', 'b3300000-0000-0000-0000-000000000001', 'b3400000-0000-0000-0000-000000000001', 'personal', DATE '2027-01-07', DATE '2027-01-07', 1, 'Manager own request', 'pending'),
  ('b3500000-0000-0000-0000-000000000004', 'b3300000-0000-0000-0000-000000000001', 'b3400000-0000-0000-0000-000000000002', 'sick', DATE '2027-01-08', DATE '2027-01-08', 1, 'A staff request to deny', 'pending')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"b3100000-0000-0000-0000-000000000002","role":"authenticated"}', false);

-- Ordinary staff cannot approve another member's request.
DO $staff_denial$
BEGIN
  BEGIN
    PERFORM public.approve_time_off('b3500000-0000-0000-0000-000000000001');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff cannot approve time off';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: ordinary staff approved time off';
END
$staff_denial$;

SELECT set_config('request.jwt.claims',
  '{"sub":"b3100000-0000-0000-0000-000000000001","role":"authenticated"}', false);

-- Manager cannot approve or deny another business' request.
DO $cross_tenant_approval$
BEGIN
  BEGIN
    PERFORM public.approve_time_off('b3500000-0000-0000-0000-000000000002');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business time-off approval denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: manager approved another business time-off request';
END
$cross_tenant_approval$;

DO $cross_tenant_denial$
BEGIN
  BEGIN
    PERFORM public.deny_time_off('b3500000-0000-0000-0000-000000000002', 'Not our employee');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business time-off denial denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: manager denied another business time-off request';
END
$cross_tenant_denial$;

-- Manager cannot approve their own request.
DO $self_approval$
BEGIN
  BEGIN
    PERFORM public.approve_time_off('b3500000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: self-approval denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: manager approved their own leave';
END
$self_approval$;

-- Same-business manager may approve and deny another member's pending request.
SELECT public.approve_time_off('b3500000-0000-0000-0000-000000000001');
SELECT public.deny_time_off('b3500000-0000-0000-0000-000000000004', 'Coverage requirements');

RESET ROLE;
DO $persisted$
BEGIN
  IF (SELECT status FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000001') <> 'approved' THEN
    RAISE EXCEPTION 'FAIL: authorized approval did not persist';
  END IF;
  IF (SELECT approved_by FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000001') <> 'b3400000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'FAIL: approval actor was not persisted';
  END IF;
  IF (SELECT status FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000004') <> 'denied' THEN
    RAISE EXCEPTION 'FAIL: authorized denial did not persist';
  END IF;
  IF (SELECT denial_reason FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000004') <> 'Coverage requirements' THEN
    RAISE EXCEPTION 'FAIL: denial reason did not persist';
  END IF;
  IF (SELECT status FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000002') <> 'pending' THEN
    RAISE EXCEPTION 'FAIL: cross-business request changed';
  END IF;
  IF (SELECT status FROM public.time_off_requests WHERE id='b3500000-0000-0000-0000-000000000003') <> 'pending' THEN
    RAISE EXCEPTION 'FAIL: self-approval request changed';
  END IF;
  RAISE NOTICE 'PASS: time-off role, tenant, self-approval and persisted-state boundaries';
END
$persisted$;

ROLLBACK;
