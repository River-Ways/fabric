-- Self-service profile updates must never mutate staff authority or tenant identity.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('62220000-0000-0000-0000-000000000001', 'Staff Column Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('62220000-0000-0000-0000-000000000101', 'Staff Column Business A', '62220000-0000-0000-0000-000000000001'),
 ('62220000-0000-0000-0000-000000000102', 'Staff Column Business B', '62220000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('62220000-0000-0000-0000-000000000201', 'staff-column-owner@test.invalid'),
 ('62220000-0000-0000-0000-000000000202', 'staff-column-employee@test.invalid'),
 ('62220000-0000-0000-0000-000000000203', 'staff-column-peer@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('62220000-0000-0000-0000-000000000301', '62220000-0000-0000-0000-000000000101', '62220000-0000-0000-0000-000000000201', 'staff-column-owner@test.invalid', 'Staff Column Owner', 'Staff Column Owner', 'owner', 'owner', TRUE, TRUE),
 ('62220000-0000-0000-0000-000000000302', '62220000-0000-0000-0000-000000000101', '62220000-0000-0000-0000-000000000202', 'staff-column-employee@test.invalid', 'Staff Column Employee', 'Staff Column Employee', 'staff', 'staff', TRUE, TRUE),
 ('62220000-0000-0000-0000-000000000303', '62220000-0000-0000-0000-000000000101', '62220000-0000-0000-0000-000000000203', 'staff-column-peer@test.invalid', 'Staff Column Peer', 'Staff Column Peer', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

DO $column_privilege_inventory$
BEGIN
  IF NOT has_column_privilege('authenticated','public.staff','full_name','UPDATE')
     OR NOT has_column_privilege('authenticated','public.staff','avatar_url','UPDATE')
     OR NOT has_column_privilege('authenticated','public.staff','phone','UPDATE') THEN
    RAISE EXCEPTION 'TEST FAIL: approved profile update columns are not writable';
  END IF;
  IF has_column_privilege('authenticated','public.staff','role','UPDATE')
     OR has_column_privilege('authenticated','public.staff','business_id','UPDATE')
     OR has_column_privilege('authenticated','public.staff','active','UPDATE')
     OR has_column_privilege('authenticated','public.staff','is_active','UPDATE')
     OR has_column_privilege('authenticated','public.staff','member_kind','UPDATE')
     OR has_column_privilege('authenticated','public.staff','user_id','UPDATE') THEN
    RAISE EXCEPTION 'TEST FAIL: authority or identity columns remain writable by clients';
  END IF;
  IF has_table_privilege('authenticated','public.staff','INSERT')
     OR has_table_privilege('authenticated','public.staff','DELETE')
     OR has_table_privilege('authenticated','public.staff','UPDATE') THEN
    RAISE EXCEPTION 'TEST FAIL: broad staff table DML privilege remains';
  END IF;
  RAISE NOTICE 'PASS: only explicitly approved profile columns are writable';
END
$column_privilege_inventory$;

SELECT set_config('request.jwt.claims', json_build_object('sub','62220000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $self_profile_write$
DECLARE v_rows INTEGER;
BEGIN
  UPDATE public.staff SET full_name='Updated Employee Name', phone='+15550000000'
  WHERE id='62220000-0000-0000-0000-000000000302';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: employee cannot update permitted own profile fields';
  END IF;

  BEGIN
    UPDATE public.staff SET role='owner'
    WHERE id='62220000-0000-0000-0000-000000000302';
    RAISE EXCEPTION 'TEST FAIL: employee changed own role';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: self-promotion through staff table denied';
  END;
  BEGIN
    UPDATE public.staff SET business_id='62220000-0000-0000-0000-000000000102'
    WHERE id='62220000-0000-0000-0000-000000000302';
    RAISE EXCEPTION 'TEST FAIL: employee changed own business membership';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: business membership mutation denied';
  END;
  BEGIN
    UPDATE public.staff SET active=FALSE, is_active=FALSE
    WHERE id='62220000-0000-0000-0000-000000000302';
    RAISE EXCEPTION 'TEST FAIL: employee changed own lifecycle state';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: self-deactivation and reactivation flags are protected';
  END;
  BEGIN
    UPDATE public.staff SET member_kind='owner'
    WHERE id='62220000-0000-0000-0000-000000000302';
    RAISE EXCEPTION 'TEST FAIL: employee changed own member kind';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: member kind is not self-editable';
  END;
  UPDATE public.staff SET full_name='Tampered Peer Name'
  WHERE id='62220000-0000-0000-0000-000000000303';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: employee updated another staff profile';
  END IF;
  BEGIN
    INSERT INTO public.staff (business_id, user_id, email, name, full_name, role)
    VALUES ('62220000-0000-0000-0000-000000000101',auth.uid(),'self-insert@test.invalid','Self','Self','owner');
    RAISE EXCEPTION 'TEST FAIL: employee inserted staff row directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct staff inserts denied';
  END;
  BEGIN
    DELETE FROM public.staff WHERE id='62220000-0000-0000-0000-000000000302';
    RAISE EXCEPTION 'TEST FAIL: employee deleted own staff row';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct staff deletes denied';
  END;
END
$self_profile_write$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','62220000-0000-0000-0000-000000000201','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $admin_column_boundary$
BEGIN
  BEGIN
    UPDATE public.staff SET role='owner'
    WHERE id='62220000-0000-0000-0000-000000000303';
    RAISE EXCEPTION 'TEST FAIL: owner bypassed guarded role-change RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: owners must use guarded role-change workflow';
  END;
END
$admin_column_boundary$;
RESET ROLE;

ROLLBACK;
