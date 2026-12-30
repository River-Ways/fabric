#!/usr/bin/env python3
"""One-time helper used by the PR workflow to create a forward-only migration."""
from pathlib import Path
import sys

migration_path = Path(sys.argv[1])
migration_sql = r"""
BEGIN;
DROP TRIGGER IF EXISTS staff_role_immutability ON public.staff;
DROP FUNCTION IF EXISTS public.enforce_staff_role_immutability();

CREATE OR REPLACE FUNCTION public.guard_staff_identity_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_actor_role text;
  v_actor_business_id uuid;
BEGIN
  IF (
       auth.uid() IS NULL
       AND current_user IN ('postgres', 'supabase_admin')
     )
     OR current_user = 'service_role'
     OR auth.role() = 'service_role' THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  SELECT actor.role, actor.business_id
    INTO v_actor_role, v_actor_business_id
  FROM public.get_current_staff() AS actor
  LIMIT 1;

  IF v_actor_role IS NULL OR v_actor_business_id IS NULL THEN
    RAISE EXCEPTION 'A verified business staff identity is required for staff mutations'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be created outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role = 'manager' THEN
      IF NEW.role IN ('owner', 'admin')
         OR NEW.member_kind IN ('owner', 'admin')
         OR NEW.active_role IN ('owner', 'admin') THEN
        RAISE EXCEPTION 'Managers cannot create owner or admin staff' USING ERRCODE = '42501';
      END IF;
    ELSIF v_actor_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Only business owners, admins, or managers can create staff' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id THEN
      RAISE EXCEPTION 'Staff cannot change tenant association or update staff outside their business'
        USING ERRCODE = '42501';
    END IF;

    IF v_actor_role IN ('owner', 'admin') THEN
      RETURN NEW;
    ELSIF v_actor_role = 'manager' THEN
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Managers cannot change staff identity, role, membership, or activation state'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    ELSE
      IF OLD.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Staff may update only their own profile' USING ERRCODE = '42501';
      END IF;
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Staff may update profile fields only; role and tenant identity are protected'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be deleted outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role IN ('owner', 'admin') THEN RETURN OLD; END IF;
    IF v_actor_role = 'manager'
       AND OLD.role NOT IN ('owner', 'admin')
       AND OLD.member_kind NOT IN ('owner', 'admin') THEN
      RETURN OLD;
    END IF;
    RAISE EXCEPTION 'This role cannot delete the selected staff record' USING ERRCODE = '42501';
  END IF;
  RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS staff_identity_scope_guard ON public.staff;
CREATE TRIGGER staff_identity_scope_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.staff
FOR EACH ROW EXECUTE FUNCTION public.guard_staff_identity_scope();

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.platform_admins AS pa
    JOIN auth.users AS u ON lower(u.email) = lower(pa.email)
    WHERE u.id = auth.uid()
  );
$function$;

REVOKE EXECUTE ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;
ALTER TABLE public.platform_admins FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS platform_admins_read ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_write ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_select ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_insert ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_update ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_delete ON public.platform_admins;

CREATE POLICY platform_admins_select ON public.platform_admins
  FOR SELECT TO authenticated USING (public.is_platform_admin());
CREATE POLICY platform_admins_insert ON public.platform_admins
  FOR INSERT TO authenticated WITH CHECK (public.is_platform_admin());
CREATE POLICY platform_admins_update ON public.platform_admins
  FOR UPDATE TO authenticated USING (public.is_platform_admin())
  WITH CHECK (public.is_platform_admin());
CREATE POLICY platform_admins_delete ON public.platform_admins
  FOR DELETE TO authenticated USING (public.is_platform_admin());

REVOKE ALL ON TABLE public.platform_admins FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.platform_admins TO authenticated;
COMMIT;
"""
migration_path.write_text(migration_sql.strip() + "\n")

test_path = Path("tests/database/04_rls_attack_suite.sql")
test_sql = test_path.read_text()
test_sql = test_sql.replace(
    "    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test')",
    "    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),\n"
    "    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),\n"
    "    ('44444444-4444-4444-4444-444444444444', 'manager-a@biz-a.test'),\n"
    "    ('55555555-5555-5555-5555-555555555555', 'new-staff@biz-a.test')"
)
test_sql = test_sql.replace(
    "    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff')",
    "    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff'),\n"
    "    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Manager A', 'manager-a@biz-a.test', 'manager', 'manager')"
)
marker = "-- CLEANUP: back to the owner role"
block = r'''
-- TEST GROUP 6: staff role and tenant identity escalation.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.attempt_write($q$
  UPDATE public.staff SET role = 'owner', member_kind = 'owner'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['staff'], 'Staff cannot self-promote to owner'
);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT business_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'], 'Staff cannot reassign their own business'
);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET user_id = '22222222-2222-2222-2222-222222222222'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT user_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['33333333-3333-3333-3333-333333333333'], 'Staff cannot rebind their auth identity'
);
UPDATE public.staff SET full_name = 'Staff A Updated'
WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  $q$SELECT full_name FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['Staff A Updated'], 'Staff can update allowed profile fields'
);

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.attempt_write($q$
  UPDATE public.staff SET role = 'owner', member_kind = 'owner'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['staff'], 'Manager cannot promote staff to owner'
);
SELECT tests.attempt_write($q$
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES ('aa000000-0000-0000-0000-000000000005',
          'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          '55555555-5555-5555-5555-555555555555',
          'Owner Attempt', 'owner-attempt@biz-a.test', 'owner', 'owner')
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000005'$q$,
  ARRAY['0'], 'Manager cannot create owner staff'
);

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
UPDATE public.staff SET role = 'manager', member_kind = 'manager'
WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['manager'], 'Business owner can assign a business role'
);
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text FROM public.platform_admins$q$,
  ARRAY['0'], 'Customer business staff cannot read the River Ways platform-admin allowlist'
);
RAISE NOTICE 'TEST GROUP 6 PASS: staff role and tenant identity guards hold';
'''
if "TEST GROUP 6: staff role and tenant identity escalation." not in test_sql:
    if marker not in test_sql:
        raise SystemExit("Cleanup marker not found in RLS attack suite")
    test_sql = test_sql.replace(marker, block + "\n" + marker, 1)
test_path.write_text(test_sql)

gate_path = Path("LAUNCH_GATE.md")
gate = gate_path.read_text()
gate = gate.replace(
    "| 2 | Role self-escalation blocked | ✅ | [db] Role immutability trigger (20260819060000) |",
    "| 2 | Staff role/tenant self-escalation | BLOCKED | [live] staff_self_update permits self-updates to role and business_id; no protective trigger exists in production and migration 20260819060000 is absent from the live ledger. A stronger forward-only guard and adversarial tests are being added; production remains unremediated. |"
)
gate = gate.replace(
    "| 4 | Live RLS attack suite against production | ✅ | [live] tests/database/04_rls_attack_suite.sql executed against production; cross-tenant read/write/RPC isolation and role controls passed; rollback left zero fixture rows |",
    "| 4 | Live RLS attack suite against production | WARN | [live] Existing cross-tenant read/write/RPC checks ran, but did not exercise direct staff self-role or business_id reassignment. Do not treat this as certification of staff identity/tenant controls. |"
)
gate = gate.replace(
    "The live RLS attack suite is independently green.",
    "Existing cross-tenant checks have run, but staff role/tenant self-escalation remains a P0 blocker; do not treat the suite as complete certification."
)
gate_path.write_text(gate)
