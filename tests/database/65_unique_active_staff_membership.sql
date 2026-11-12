-- One active staff identity per user/business is a database invariant.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('65100000-0000-0000-0000-000000000001', 'Unique Staff Membership Test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES ('65100000-0000-0000-0000-000000000101', 'Unique Staff Membership Business', '65100000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO auth.users (id, email)
VALUES ('65100000-0000-0000-0000-000000000201', 'unique-staff@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, role, active, is_active)
VALUES (
  '65100000-0000-0000-0000-000000000301',
  '65100000-0000-0000-0000-000000000101',
  '65100000-0000-0000-0000-000000000201',
  'unique-staff@test.invalid', 'Unique Staff', 'staff', TRUE, TRUE
);

DO $active_membership_uniqueness$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND indexname = 'staff_one_active_membership_per_user_business_uidx'
      AND indexdef ILIKE '%UNIQUE INDEX%'
      AND indexdef ILIKE '%COALESCE(active, true)%'
      AND indexdef ILIKE '%COALESCE(is_active, true)%'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: active staff membership uniqueness index is missing or has the wrong predicate';
  END IF;

  BEGIN
    INSERT INTO public.staff (id, business_id, user_id, email, name, role, active, is_active)
    VALUES (
      '65100000-0000-0000-0000-000000000302',
      '65100000-0000-0000-0000-000000000101',
      '65100000-0000-0000-0000-000000000201',
      'unique-staff-duplicate@test.invalid', 'Duplicate Active Staff', 'admin', TRUE, TRUE
    );
    RAISE EXCEPTION 'TEST FAIL: duplicate active staff membership was accepted';
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS: duplicate active membership rejected';
  END;

  -- The base schema also has UNIQUE (business_id, user_id), which is
  -- intentionally stronger than this active-only guard: one staff row per
  -- user/business is the established lifecycle model. Do not assert that a
  -- second inactive row is insertable; the pre-existing constraint rejects it.
END
$active_membership_uniqueness$;

ROLLBACK;
