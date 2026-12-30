-- Privacy retention presentation access is derived from the caller's
-- organization membership, not the business-level staff role.
-- The membership table exposes only the caller's own row under RLS.
BEGIN;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a9000000-0000-4000-8000-000000000001', 'privacy-owner@test.invalid'),
    ('a9000000-0000-4000-8000-000000000002', 'privacy-admin@test.invalid'),
    ('a9000000-0000-4000-8000-000000000003', 'privacy-member@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a9000000-0000-4000-8000-000000000010', 'Privacy Retention Test Organization')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active) VALUES
    ('a9000000-0000-4000-8000-000000000010', 'a9000000-0000-4000-8000-000000000001', 'group_owner', true),
    ('a9000000-0000-4000-8000-000000000010', 'a9000000-0000-4000-8000-000000000002', 'group_admin', true),
    ('a9000000-0000-4000-8000-000000000010', 'a9000000-0000-4000-8000-000000000003', 'group_member', true)
  ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = EXCLUDED.role, is_active = EXCLUDED.is_active;
END
$fixtures$;

SET LOCAL ROLE authenticated;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','a9000000-0000-4000-8000-000000000001','role','authenticated')::text,
  true
);
DO $owner_access$
DECLARE v_role text; v_other_rows integer;
BEGIN
  SELECT role INTO v_role
  FROM public.organization_memberships
  WHERE organization_id = 'a9000000-0000-4000-8000-000000000010'
    AND user_id = auth.uid()
    AND is_active
    AND role IN ('group_owner','group_admin');

  IF v_role IS DISTINCT FROM 'group_owner' THEN
    RAISE EXCEPTION 'Privacy retention access: organization owner membership not resolved';
  END IF;

  SELECT count(*) INTO v_other_rows
  FROM public.organization_memberships
  WHERE user_id <> auth.uid();

  IF v_other_rows <> 0 THEN
    RAISE EXCEPTION 'Privacy retention access: owner can read another member membership (%)', v_other_rows;
  END IF;
END
$owner_access$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','a9000000-0000-4000-8000-000000000002','role','authenticated')::text,
  true
);
DO $admin_access$
DECLARE v_role text;
BEGIN
  SELECT role INTO v_role
  FROM public.organization_memberships
  WHERE organization_id = 'a9000000-0000-4000-8000-000000000010'
    AND user_id = auth.uid()
    AND is_active
    AND role IN ('group_owner','group_admin');

  IF v_role IS DISTINCT FROM 'group_admin' THEN
    RAISE EXCEPTION 'Privacy retention access: organization admin membership not resolved';
  END IF;
END
$admin_access$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','a9000000-0000-4000-8000-000000000003','role','authenticated')::text,
  true
);
DO $member_denied$
DECLARE v_access_rows integer;
BEGIN
  SELECT count(*) INTO v_access_rows
  FROM public.organization_memberships
  WHERE organization_id = 'a9000000-0000-4000-8000-000000000010'
    AND user_id = auth.uid()
    AND is_active
    AND role IN ('group_owner','group_admin');

  IF v_access_rows <> 0 THEN
    RAISE EXCEPTION 'Privacy retention access: ordinary organization member received management access';
  END IF;
END
$member_denied$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', true);
ROLLBACK;
