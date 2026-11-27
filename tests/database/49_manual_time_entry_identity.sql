-- Regression: manual time entries must bind business_id and staff_id to
-- the same active membership. Run only in the disposable CI database.

BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('e4900000-0000-4000-8000-000000000008', 'Manual Time Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e4900000-0000-4000-8000-000000000001', 'Manual Time A', 'e4900000-0000-4000-8000-000000000008'),
  ('e4900000-0000-4000-8000-000000000002', 'Manual Time B', 'e4900000-0000-4000-8000-000000000008')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
  ('e4900000-0000-4000-8000-000000000003', 'manual.time.actor@probe.test', '{"full_name":"Manual Time Actor"}'::jsonb),
  ('e4900000-0000-4000-8000-000000000004', 'manual.time.inactive@probe.test', '{"full_name":"Inactive Actor"}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind,
  active, is_active, created_at
) VALUES
  ('e4900000-0000-4000-8000-000000000005',
   'e4900000-0000-4000-8000-000000000001',
   'e4900000-0000-4000-8000-000000000003',
   'Manual Actor A', 'Manual Actor A', 'manual.actor.a@probe.test', 'staff', 'staff',
   true, true, '2020-01-01T00:00:00Z'),
  ('e4900000-0000-4000-8000-000000000006',
   'e4900000-0000-4000-8000-000000000002',
   'e4900000-0000-4000-8000-000000000003',
   'Manual Actor B', 'Manual Actor B', 'manual.actor.b@probe.test', 'staff', 'staff',
   true, true, '2021-01-01T00:00:00Z'),
  ('e4900000-0000-4000-8000-000000000007',
   'e4900000-0000-4000-8000-000000000002',
   'e4900000-0000-4000-8000-000000000004',
   'Inactive Actor', 'Inactive Actor', 'manual.time.inactive@probe.test', 'staff', 'staff',
   false, false, '2020-01-01T00:00:00Z')
ON CONFLICT (id) DO NOTHING;

DO $active$
DECLARE
  v_entry_id uuid;
  v_selected_entry_id uuid;
  v_business_id uuid;
  v_staff_id uuid;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e4900000-0000-4000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );

  v_entry_id := public.add_manual_time_entry(
    'Security regression entry',
    '2026-11-19T09:00:00Z',
    '2026-11-19T10:00:00Z',
    true,
    ARRAY['security']
  );

  SELECT business_id, staff_id INTO v_business_id, v_staff_id
  FROM public.time_entries WHERE id = v_entry_id;

  IF v_business_id IS DISTINCT FROM 'e4900000-0000-4000-8000-000000000001'::uuid
     OR v_staff_id IS DISTINCT FROM 'e4900000-0000-4000-8000-000000000005'::uuid THEN
    RAISE EXCEPTION 'TEST FAIL: compatibility wrapper did not resolve one consistent membership';
  END IF;

  -- The current UI passes its selected business. The RPC must use that exact
  -- membership instead of silently selecting the user's first business.
  v_selected_entry_id := public.add_manual_time_entry(
    'Selected business entry',
    '2026-11-19T11:00:00Z',
    '2026-11-19T12:00:00Z',
    true,
    ARRAY['selected-business'],
    'e4900000-0000-4000-8000-000000000002'
  );

  SELECT business_id, staff_id INTO v_business_id, v_staff_id
  FROM public.time_entries WHERE id = v_selected_entry_id;

  IF v_business_id IS DISTINCT FROM 'e4900000-0000-4000-8000-000000000002'::uuid
     OR v_staff_id IS DISTINCT FROM 'e4900000-0000-4000-8000-000000000006'::uuid THEN
    RAISE EXCEPTION 'TEST FAIL: selected business did not resolve to its matching staff membership';
  END IF;
END
$active$;

DO $inactive$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e4900000-0000-4000-8000-000000000004', 'role', 'authenticated')::text,
    true
  );

  BEGIN
    PERFORM public.add_manual_time_entry(
      'Inactive membership must fail',
      '2026-11-19T09:00:00Z',
      '2026-11-19T10:00:00Z',
      true,
      '{}'
    );
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS: inactive membership cannot create a manual time entry';
      RETURN;
  END;

  RAISE EXCEPTION 'TEST FAIL: inactive membership created a manual time entry';
END
$inactive$;

DO $invalid_time$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e4900000-0000-4000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );

  BEGIN
    PERFORM public.add_manual_time_entry(
      'Invalid interval',
      '2026-11-19T10:00:00Z',
      '2026-11-19T09:00:00Z',
      true,
      '{}'
    );
  EXCEPTION
    WHEN invalid_parameter_value THEN
      RAISE NOTICE 'PASS: invalid time interval is rejected';
      RETURN;
  END;

  RAISE EXCEPTION 'TEST FAIL: invalid time interval was accepted';
END
$invalid_time$;

ROLLBACK;
