-- Regression: staff cannot self-promote, move business membership or
-- reactivate their own access through the staff_self_update policy.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e8000000-0000-8000-8000-000000000001', 'Staff Authority Test Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e8000000-0000-8000-8000-000000000002', 'Staff Authority A', 'e8000000-0000-8000-8000-000000000001'),
    ('e8000000-0000-8000-8000-000000000003', 'Staff Authority B', 'e8000000-0000-8000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e8000000-0000-8000-8000-000000000004', 'authority-owner@probe.test'),
    ('e8000000-0000-8000-8000-000000000005', 'authority-admin@probe.test'),
    ('e8000000-0000-8000-8000-000000000006', 'authority-member@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('e8000000-0000-8000-8000-000000000007', 'e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000004', 'Owner', 'Owner', 'owner@probe.test', 'owner', 'staff', true, true),
    ('e8000000-0000-8000-8000-000000000008', 'e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000005', 'Admin', 'Admin', 'admin@probe.test', 'admin', 'staff', true, true),
    ('e8000000-0000-8000-8000-000000000009', 'e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000006', 'Member', 'Member', 'member@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$fixture$;

-- An ordinary member cannot move their own membership to another business.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e8000000-0000-8000-8000-000000000006', 'role', 'authenticated')::text,
  false
);
SET LOCAL ROLE authenticated;
UPDATE public.staff
   SET avatar_url = 'https://assets.probe.test/member-avatar.png'
 WHERE id = 'e8000000-0000-8000-8000-000000000009';

DO $member$
BEGIN
  BEGIN
    UPDATE public.staff
       SET business_id = 'e8000000-0000-8000-8000-000000000003'
     WHERE id = 'e8000000-0000-8000-8000-000000000009';
    RAISE EXCEPTION 'TEST FAIL: member moved their own business membership';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: member cannot move business membership';
  END;

  BEGIN
    UPDATE public.staff
       SET is_active = false
     WHERE id = 'e8000000-0000-8000-8000-000000000009';
    RAISE EXCEPTION 'TEST FAIL: member deactivated their own access';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: member cannot deactivate/reactivate their own access';
  END;
END
$member$;
RESET ROLE;

-- An admin cannot promote themselves or create another owner account.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e8000000-0000-8000-8000-000000000005', 'role', 'authenticated')::text,
  false
);
SET LOCAL ROLE authenticated;
DO $admin$
BEGIN
  BEGIN
    UPDATE public.staff
       SET role = 'owner'
     WHERE id = 'e8000000-0000-8000-8000-000000000008';
    RAISE EXCEPTION 'TEST FAIL: admin promoted themselves to owner';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: admin cannot self-promote';
  END;

  BEGIN
    UPDATE public.staff
       SET role = 'owner'
     WHERE id = 'e8000000-0000-8000-8000-000000000009';
    RAISE EXCEPTION 'TEST FAIL: admin promoted another member to owner';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: admin cannot create owner accounts';
  END;
END
$admin$;
RESET ROLE;

DO $assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
    WHERE id = 'e8000000-0000-8000-8000-000000000009'
      AND business_id = 'e8000000-0000-8000-8000-000000000002'
      AND role = 'staff'
      AND is_active IS TRUE
      AND active IS TRUE
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: protected staff authority fields changed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff
    WHERE id = 'e8000000-0000-8000-8000-000000000008'
      AND role = 'admin'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: admin role changed after rejected self-promotion';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
    WHERE id = 'e8000000-0000-8000-8000-000000000009'
      AND avatar_url = 'https://assets.probe.test/member-avatar.png'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: permitted self-service avatar update was blocked';
  END IF;
END
$assert$;

ROLLBACK;
