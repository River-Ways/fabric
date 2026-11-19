-- Regression: ordinary business members cannot edit business-level settings.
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
  VALUES ('e7000000-0000-7000-8000-000000000001', 'Business Update Guard Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e7000000-0000-7000-8000-000000000002', 'Business Update Guard A', 'e7000000-0000-7000-8000-000000000001'),
    ('e7000000-0000-7000-8000-000000000003', 'Business Update Guard B', 'e7000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e7000000-0000-7000-8000-000000000004', 'business-owner@probe.test'),
    ('e7000000-0000-7000-8000-000000000005', 'business-member@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('e7000000-0000-7000-8000-000000000006', 'e7000000-0000-7000-8000-000000000002',
     'e7000000-0000-7000-8000-000000000004', 'Owner', 'Owner', 'owner@probe.test', 'owner', 'staff', true, true),
    ('e7000000-0000-7000-8000-000000000007', 'e7000000-0000-7000-8000-000000000002',
     'e7000000-0000-7000-8000-000000000005', 'Member', 'Member', 'member@probe.test', 'staff', 'staff', true, true)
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

-- Owner can update the business profile.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e7000000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
  false
);
SET LOCAL ROLE authenticated;
UPDATE public.businesses
   SET name = 'Business Update Guard A - owner edit'
 WHERE id = 'e7000000-0000-7000-8000-000000000002';
RESET ROLE;

DO $owner_assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.businesses
    WHERE id = 'e7000000-0000-7000-8000-000000000002'
      AND name = 'Business Update Guard A - owner edit'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: business owner could not update business profile';
  END IF;
END
$owner_assert$;

-- Ordinary member is in the same business but must not update business settings.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e7000000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
  false
);
SET LOCAL ROLE authenticated;
UPDATE public.businesses
   SET name = 'UNAUTHORIZED member edit'
 WHERE id = 'e7000000-0000-7000-8000-000000000002';
RESET ROLE;

DO $member_assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.businesses
    WHERE id = 'e7000000-0000-7000-8000-000000000002'
      AND name = 'Business Update Guard A - owner edit'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary member updated business settings';
  END IF;
END
$member_assert$;

ROLLBACK;
