-- River Ways MFA gate: legacy UUID overload must not bypass AAL2 or
-- authorize a different platform-admin identity.
\set ON_ERROR_STOP on
BEGIN;
DO $mfa_boundary$
DECLARE
  v_admin uuid := 'f3a10000-0000-4000-8000-000000000001';
  v_other uuid := 'f3a10000-0000-4000-8000-000000000002';
  v_admin_email text := 'mfa-bridge-admin-1@example.com';
  v_other_email text := 'mfa-bridge-admin-2@example.com';
  v_has_no_default boolean;
BEGIN
  DELETE FROM public.riverways_admins
   WHERE lower(email) IN (v_admin_email, v_other_email);
  DELETE FROM auth.users
   WHERE id IN (v_admin, v_other) OR lower(email) IN (v_admin_email, v_other_email);

  INSERT INTO auth.users (id, email, encrypted_password, raw_user_meta_data, created_at)
  VALUES
    (v_admin, v_admin_email, '', '{}'::jsonb, now()),
    (v_other, v_other_email, '', '{}'::jsonb, now());

  INSERT INTO public.riverways_admins (email, added_by, mfa_required)
  VALUES
    (v_admin_email, 'mfa-regression-test', true),
    (v_other_email, 'mfa-regression-test', true);

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_admin::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  IF public.is_riverways_admin() OR public.is_riverways_admin(v_admin) THEN
    RAISE EXCEPTION 'AAL1 session must not pass either River Ways admin signature';
  END IF;

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_admin::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  IF NOT public.is_riverways_admin() OR NOT public.is_riverways_admin(v_admin) THEN
    RAISE EXCEPTION 'AAL2 allowlisted user must pass both River Ways admin signatures';
  END IF;
  IF public.is_riverways_admin(v_other) THEN
    RAISE EXCEPTION 'Caller must not authorize another allowlisted admin by supplying their UUID';
  END IF;

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_admin::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  IF public.is_riverways_admin(v_admin) THEN
    RAISE EXCEPTION 'Legacy UUID overload bypassed the MFA requirement';
  END IF;

  SELECT p.proargdefaults IS NULL INTO v_has_no_default
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='is_riverways_admin' AND p.pronargs=1;
  IF NOT COALESCE(v_has_no_default, false) THEN
    RAISE EXCEPTION 'UUID compatibility overload must not retain a default argument';
  END IF;
  IF has_function_privilege('anon','public.is_riverways_admin(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_riverways_admin(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'UUID compatibility overload grants violate the authenticated-only boundary';
  END IF;
END;
$mfa_boundary$;
ROLLBACK;

SELECT 'PASS: River Ways admin UUID compatibility overload enforces caller identity and AAL2' AS result;
