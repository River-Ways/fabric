-- Regression coverage for atomic leave submission and transitions.
-- Run after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/47_leave_request_atomic_workflow.sql

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    true
  );
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_user(uuid) TO authenticated;

INSERT INTO auth.users (id, email) VALUES
  ('f7000000-0000-0000-0000-000000000001', 'leave-owner-a@tenant.test'),
  ('f7000000-0000-0000-0000-000000000002', 'leave-staff-a@tenant.test'),
  ('f7000000-0000-0000-0000-000000000003', 'leave-owner-b@tenant.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('f7001000-0000-0000-0000-000000000001', 'Leave tenant A'),
  ('f7001000-0000-0000-0000-000000000002', 'Leave tenant B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('f7002000-0000-0000-0000-000000000001', 'Leave business A', 'f7001000-0000-0000-0000-000000000001'),
  ('f7002000-0000-0000-0000-000000000002', 'Leave business B', 'f7001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, is_active, active
) VALUES
  ('f7000000-0000-0000-0000-000000000001', 'f7002000-0000-0000-0000-000000000001', 'f7000000-0000-0000-0000-000000000001', 'Owner A', 'Owner A', 'leave-owner-a@tenant.test', 'owner', 'owner', true, true),
  ('f7000000-0000-0000-0000-000000000002', 'f7002000-0000-0000-0000-000000000001', 'f7000000-0000-0000-0000-000000000002', 'Staff A', 'Staff A', 'leave-staff-a@tenant.test', 'staff', 'staff', true, true),
  ('f7000000-0000-0000-0000-000000000003', 'f7002000-0000-0000-0000-000000000002', 'f7000000-0000-0000-0000-000000000003', 'Owner B', 'Owner B', 'leave-owner-b@tenant.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_types (id, business_id, name, code, days_per_year, is_active)
VALUES
  ('f7003000-0000-0000-0000-000000000001', 'f7002000-0000-0000-0000-000000000001', 'Annual Leave', 'ANNUAL', 20, true),
  ('f7003000-0000-0000-0000-000000000002', 'f7002000-0000-0000-0000-000000000002', 'Annual Leave', 'ANNUAL', 20, true)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('f7000000-0000-0000-0000-000000000002');

DO $test$
DECLARE
  v_approved_id uuid;
  v_rejected_id uuid;
  v_foreign_id uuid;
  v_balance public.leave_balances%ROWTYPE;
  v_used_days INTEGER;
  v_denied boolean := false;
  v_invalid boolean := false;
BEGIN
  v_approved_id := public.submit_leave_request(
    'f7003000-0000-0000-0000-000000000001',
    CURRENT_DATE + 10, CURRENT_DATE + 11, 2, false, null, 'Family commitment'
  );
  v_rejected_id := public.submit_leave_request(
    'f7003000-0000-0000-0000-000000000001',
    CURRENT_DATE + 20, CURRENT_DATE + 20, 1, false, null, 'Personal appointment'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_requests
    WHERE id = v_approved_id
      AND business_id = 'f7002000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'FAIL: atomic leave submission did not persist the owning business id';
  END IF;

  SELECT * INTO v_balance FROM public.leave_balances
   WHERE staff_id = 'f7000000-0000-0000-0000-000000000002'
     AND leave_type_id = 'f7003000-0000-0000-0000-000000000001'
     AND year = EXTRACT(YEAR FROM CURRENT_DATE)::integer;
  IF v_balance.pending_days <> 3 OR v_balance.used_days <> 0 THEN
    RAISE EXCEPTION 'FAIL: submission did not reserve pending balance atomically';
  END IF;
  RAISE NOTICE 'PASS: leave submission reserves pending balance';

  -- Authenticated staff cannot bypass the atomic RPC and mutate request state
  -- or the leave balance directly.
  UPDATE public.leave_requests SET status = 'approved' WHERE id = v_approved_id;
  IF FOUND THEN
    RAISE EXCEPTION 'FAIL: direct leave request status mutation was accepted';
  END IF;

  UPDATE public.leave_balances SET used_days = 99
  WHERE staff_id = 'f7000000-0000-0000-0000-000000000002'
    AND leave_type_id = 'f7003000-0000-0000-0000-000000000001';
  IF FOUND THEN
    RAISE EXCEPTION 'FAIL: direct leave balance mutation was accepted';
  END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.leave_requests (
      business_id, staff_id, leave_type_id, start_date, end_date, total_days, status
    ) VALUES (
      'f7002000-0000-0000-0000-000000000001',
      'f7000000-0000-0000-0000-000000000002',
      'f7003000-0000-0000-0000-000000000001',
      CURRENT_DATE + 40, CURRENT_DATE + 40, 1, 'pending'
    );
    RAISE EXCEPTION 'FAIL: direct leave request insert was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: direct leave request insert was accepted'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.submit_leave_request(
      'f7003000-0000-0000-0000-000000000002',
      CURRENT_DATE + 30, CURRENT_DATE + 30, 1, false, null, 'Cross tenant'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: cross-tenant leave type was accepted';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant leave type is denied';

  BEGIN
    PERFORM public.submit_leave_request(
      'f7003000-0000-0000-0000-000000000001',
      CURRENT_DATE + 10, CURRENT_DATE + 10, 1, false, null, 'Overlapping dates'
    );
  EXCEPTION WHEN exclusion_violation THEN
    v_invalid := true;
  END;
  IF NOT v_invalid THEN
    RAISE EXCEPTION 'FAIL: overlapping leave dates were accepted';
  END IF;
  RAISE NOTICE 'PASS: overlapping pending leave is denied';

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'f7000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text,
    true
  );

  SELECT count(*) INTO v_used_days
  FROM public.leave_requests
  WHERE business_id = 'f7002000-0000-0000-0000-000000000001';
  IF v_used_days <> 2 THEN
    RAISE EXCEPTION 'FAIL: business manager cannot read team leave requests';
  END IF;

  PERFORM public.transition_leave_request(v_approved_id, 'approve', null);
  SELECT * INTO v_balance FROM public.leave_balances
   WHERE staff_id = 'f7000000-0000-0000-0000-000000000002'
     AND leave_type_id = 'f7003000-0000-0000-0000-000000000001'
     AND year = EXTRACT(YEAR FROM CURRENT_DATE)::integer;
  IF v_balance.pending_days <> 1 OR v_balance.used_days <> 2 THEN
    RAISE EXCEPTION 'FAIL: approval did not atomically transfer pending to used';
  END IF;
  RAISE NOTICE 'PASS: approval atomically transfers reserved days to used';

  PERFORM public.transition_leave_request(v_rejected_id, 'reject', 'Insufficient handover coverage');
  SELECT * INTO v_balance FROM public.leave_balances
   WHERE staff_id = 'f7000000-0000-0000-0000-000000000002'
     AND leave_type_id = 'f7003000-0000-0000-0000-000000000001'
     AND year = EXTRACT(YEAR FROM CURRENT_DATE)::integer;
  IF v_balance.pending_days <> 0 OR v_balance.used_days <> 2 THEN
    RAISE EXCEPTION 'FAIL: rejection did not release reserved days';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.leave_requests
     WHERE id = v_rejected_id
       AND status = 'rejected'
       AND rejection_reason = 'Insufficient handover coverage'
       AND rejected_by = 'f7000000-0000-0000-0000-000000000001'
       AND rejected_at IS NOT NULL
       AND approved_by IS NULL
       AND approved_at IS NULL
  ) THEN
    RAISE EXCEPTION 'FAIL: rejection actor and reason were not persisted';
  END IF;
  RAISE NOTICE 'PASS: rejection releases reservation and records actor/reason';

  v_invalid := false;
  BEGIN
    PERFORM public.transition_leave_request(v_approved_id, 'approve', null);
  EXCEPTION WHEN object_not_in_prerequisite_state THEN
    v_invalid := true;
  END;
  IF NOT v_invalid THEN
    RAISE EXCEPTION 'FAIL: duplicate approval was accepted';
  END IF;
  RAISE NOTICE 'PASS: duplicate approval is refused';

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'f7000000-0000-0000-0000-000000000003', 'role', 'authenticated')::text,
    true
  );
  v_foreign_id := public.submit_leave_request(
    'f7003000-0000-0000-0000-000000000002',
    CURRENT_DATE + 40, CURRENT_DATE + 40, 1, false, null, 'Tenant B request'
  );
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'f7000000-0000-0000-0000-000000000001', 'role', 'authenticated')::text,
    true
  );
  v_denied := false;
  BEGIN
    PERFORM public.transition_leave_request(v_foreign_id, 'approve', null);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: cross-tenant leave transition was accepted';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant leave transition is denied';
END
$test$;

ROLLBACK;
