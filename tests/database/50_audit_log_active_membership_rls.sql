-- Audit-log SELECT is restricted to active owners/admins in the same business.
BEGIN;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a5000000-0000-4000-8000-000000000001', 'audit-owner-active@test.invalid'),
    ('a5000000-0000-4000-8000-000000000002', 'audit-owner-inactive@test.invalid'),
    ('a5000000-0000-4000-8000-000000000003', 'audit-owner-is-inactive@test.invalid'),
    ('a5000000-0000-4000-8000-000000000004', 'audit-staff@test.invalid'),
    ('a5000000-0000-4000-8000-000000000005', 'audit-other-business-owner@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name) VALUES
    ('a5000000-0000-4000-8000-000000000010', 'Audit RLS Business A'),
    ('a5000000-0000-4000-8000-000000000011', 'Audit RLS Business B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a5000000-0000-4000-8000-000000000021', 'a5000000-0000-4000-8000-000000000010', 'a5000000-0000-4000-8000-000000000001', 'Active Owner', 'audit-owner-active@test.invalid', 'owner', 'owner', true, true),
    ('a5000000-0000-4000-8000-000000000022', 'a5000000-0000-4000-8000-000000000010', 'a5000000-0000-4000-8000-000000000002', 'Inactive Owner', 'audit-owner-inactive@test.invalid', 'owner', 'owner', true, false),
    ('a5000000-0000-4000-8000-000000000023', 'a5000000-0000-4000-8000-000000000010', 'a5000000-0000-4000-8000-000000000003', 'Is Inactive Owner', 'audit-owner-is-inactive@test.invalid', 'owner', 'owner', false, true),
    ('a5000000-0000-4000-8000-000000000024', 'a5000000-0000-4000-8000-000000000010', 'a5000000-0000-4000-8000-000000000004', 'Ordinary Staff', 'audit-staff@test.invalid', 'staff', 'staff', true, true),
    ('a5000000-0000-4000-8000-000000000025', 'a5000000-0000-4000-8000-000000000011', 'a5000000-0000-4000-8000-000000000005', 'Other Owner', 'audit-other-business-owner@test.invalid', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO UPDATE
    SET is_active = EXCLUDED.is_active, active = EXCLUDED.active, role = EXCLUDED.role;

  INSERT INTO public.audit_logs (id, business_id, user_id, action, entity_type, entity_id)
  VALUES
    ('a5000000-0000-4000-8000-000000000031', 'a5000000-0000-4000-8000-000000000010', 'a5000000-0000-4000-8000-000000000001', 'read', 'audit_rls_probe', 'a5000000-0000-4000-8000-000000000041'),
    ('a5000000-0000-4000-8000-000000000032', 'a5000000-0000-4000-8000-000000000011', 'a5000000-0000-4000-8000-000000000005', 'read', 'audit_rls_probe', 'a5000000-0000-4000-8000-000000000042')
  ON CONFLICT (id) DO NOTHING;
END
$fixtures$;

SET LOCAL ROLE authenticated;

SELECT set_config('request.jwt.claims', json_build_object('sub','a5000000-0000-4000-8000-000000000001','role','authenticated')::text, true);
DO $active_owner$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.audit_logs
  WHERE id = 'a5000000-0000-4000-8000-000000000031';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Active owner cannot read own business audit log'; END IF;
  SELECT count(*) INTO v_count FROM public.audit_logs
  WHERE id = 'a5000000-0000-4000-8000-000000000032';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Active owner can read another business audit log'; END IF;
END
$active_owner$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a5000000-0000-4000-8000-000000000002','role','authenticated')::text, true);
DO $inactive_active_flag$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.audit_logs
  WHERE id = 'a5000000-0000-4000-8000-000000000031';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Owner with active=false can read audit logs'; END IF;
END
$inactive_active_flag$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a5000000-0000-4000-8000-000000000003','role','authenticated')::text, true);
DO $inactive_is_active_flag$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.audit_logs
  WHERE id = 'a5000000-0000-4000-8000-000000000031';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Owner with is_active=false can read audit logs'; END IF;
END
$inactive_is_active_flag$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a5000000-0000-4000-8000-000000000004','role','authenticated')::text, true);
DO $ordinary_staff$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.audit_logs
  WHERE id = 'a5000000-0000-4000-8000-000000000031';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Ordinary staff can read audit logs'; END IF;
END
$ordinary_staff$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', true);
ROLLBACK;
