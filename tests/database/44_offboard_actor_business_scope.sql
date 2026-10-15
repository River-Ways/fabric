-- Regression: offboard_staff must resolve the actor role inside the target's business.
-- A person can hold different staff roles in different subsidiaries. The
-- function definition contract makes the business scope deterministic; the
-- behavioral probe proves an authorized local admin can offboard local staff.
-- Run in the disposable database created by scripts/verify-local-ci.sh.

BEGIN;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES ('e4000000-0000-4000-8000-000000000001', 'Offboard Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e4000000-0000-4000-8000-000000000002', 'Offboard Scope A', 'e4000000-0000-4000-8000-000000000001'),
    ('e4000000-0000-4000-8000-000000000003', 'Offboard Scope B', 'e4000000-0000-4000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    ('e4000000-0000-4000-8000-000000000004', 'scope.actor@probe.test', '{"full_name":"Scope Actor"}'::jsonb),
    ('e4000000-0000-4000-8000-000000000005', 'scope.target@probe.test', '{"full_name":"Scope Target"}'::jsonb)
  ON CONFLICT (id) DO NOTHING;

  -- Insert the target-business membership first; the same identity also has
  -- a less privileged membership in another business.
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('e4000000-0000-4000-8000-000000000006', 'e4000000-0000-4000-8000-000000000003',
     'e4000000-0000-4000-8000-000000000004', 'Scope Actor B', 'Scope Actor B', 'scope.actor.b@probe.test', 'admin', 'staff', true, true),
    ('e4000000-0000-4000-8000-000000000007', 'e4000000-0000-4000-8000-000000000002',
     'e4000000-0000-4000-8000-000000000004', 'Scope Actor A', 'Scope Actor A', 'scope.actor.a@probe.test', 'staff', 'staff', true, true),
    ('e4000000-0000-4000-8000-000000000008', 'e4000000-0000-4000-8000-000000000003',
     'e4000000-0000-4000-8000-000000000005', 'Scope Target', 'Scope Target', 'scope.target@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- Structural regression: authorization must be scoped to the target tenant,
-- not whichever staff row happens to be returned first for auth.uid().
DO $contract$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.offboard_staff(uuid,uuid,text,timestamptz)'::regprocedure)
    INTO v_definition;

  IF position('business_id=v_target.business_id' IN replace(v_definition, ' ', '')) = 0
     AND position('business_id = v_target.business_id' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: offboard_staff actor lookup is not scoped to target business';
  END IF;
END
$contract$;

-- Behavioral regression: admin in business B can offboard a member in B even
-- though the same user has only staff permissions in business A.
DO $behavior$
DECLARE
  v_active boolean;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e4000000-0000-4000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  PERFORM public.offboard_staff(
    'e4000000-0000-4000-8000-000000000008',
    NULL,
    'business-scope regression',
    now()
  );

  SELECT is_active INTO v_active FROM public.staff
  WHERE id = 'e4000000-0000-4000-8000-000000000008';

  IF v_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: target member was not deactivated by authorized local admin';
  END IF;

  RAISE NOTICE 'PASS: offboard_staff uses the target business membership and preserves tenant scope';
END
$behavior$;

ROLLBACK;
