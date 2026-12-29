-- River Ways MFA gate: preserve legacy roster access for enrollment,
-- require AAL2 for admin authority, and prevent UUID identity spoofing.
\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS platform;
CREATE TABLE IF NOT EXISTS platform.riverways_admins (
  user_id uuid PRIMARY KEY,
  active boolean NOT NULL DEFAULT true,
  mfa_required boolean NOT NULL DEFAULT true
);
ALTER TABLE platform.riverways_admins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE platform.riverways_admins FROM PUBLIC, anon, authenticated, service_role;

DO $mfa_boundary$
DECLARE
  v_admin uuid := 'f3a10000-0000-4000-8000-000000000001';
  v_other uuid := 'f3a10000-0000-4000-8000-000000000002';
  v_admin_email text := 'mfa-bridge-admin-1@example.com';
  v_other_email text := 'mfa-bridge-admin-2@example.com';
  v_status jsonb;
  v_has_no_default boolean;
BEGIN
  DELETE FROM public.riverways_admins
   WHERE lower(email) IN (v_admin_email, v_other_email);
  DELETE FROM platform.riverways_admins WHERE user_id IN (v_admin, v_other);
  DELETE FROM auth.users
   WHERE id IN (v_admin, v_other) OR lower(email) IN (v_admin_email, v_other_email);

  INSERT INTO auth.users (id, email, encrypted_password, raw_user_meta_data, created_at)
  VALUES
    (v_admin, v_admin_email, '', '{}'::jsonb, now()),
    (v_other, v_other_email, '', '{}'::jsonb, now());

  -- Existing production admin remains in the protected legacy roster during
  -- enrollment; new/canonical administrators use public.riverways_admins.
  -- Legacy flags cannot opt an active River Ways admin out of MFA.
  INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
  VALUES (v_admin, true, false);
  INSERT INTO public.riverways_admins (email, added_by, mfa_required)
  VALUES (v_other_email, 'mfa-regression-test', true);

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_admin::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_admin::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  v_status := public.riverways_admin_access_status();
  IF v_status->>'is_admin_member' IS DISTINCT FROM 'true'
     OR v_status->>'mfa_required' IS DISTINCT FROM 'true'
     OR v_status->>'aal' IS DISTINCT FROM 'aal1' THEN
    RAISE EXCEPTION 'Legacy admin must be recognized for MFA enrollment without receiving admin authority';
  END IF;
  IF public.is_riverways_admin() OR public.is_riverways_admin(v_admin) THEN
    RAISE EXCEPTION 'AAL1 session must not pass either River Ways admin signature';
  END IF;
  IF public.is_platform_admin() THEN
    RAISE EXCEPTION 'Platform-admin compatibility gate must fail closed for AAL1';
  END IF;

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_admin::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  IF NOT public.is_riverways_admin() OR NOT public.is_riverways_admin(v_admin) THEN
    RAISE EXCEPTION 'AAL2 legacy allowlisted user must pass both River Ways admin signatures';
  END IF;
  IF NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'Platform-admin compatibility gate rejected the MFA-verified legacy administrator';
  END IF;
  IF public.is_riverways_admin(v_other) THEN
    RAISE EXCEPTION 'Caller must not authorize another allowlisted admin by supplying their UUID';
  END IF;

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_other::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_other::text, true);
  v_status := public.riverways_admin_access_status();
  IF v_status->>'is_admin_member' IS DISTINCT FROM 'true'
     OR v_status->>'mfa_required' IS DISTINCT FROM 'true'
     OR NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'Canonical public-roster admin must pass the same AAL2 gate';
  END IF;
  IF NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'Platform-admin compatibility gate rejected the MFA-verified canonical administrator';
  END IF;

  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_other::text, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  IF public.is_riverways_admin(v_other) THEN
    RAISE EXCEPTION 'Canonical admin must not pass the UUID overload at AAL1';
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

DROP TABLE platform.riverways_admins;
DO $canonical_only$
DECLARE v_other uuid := 'f3a10000-0000-4000-8000-000000000002';
BEGIN
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub', v_other::text, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  PERFORM set_config('request.jwt.claim.sub', v_other::text, true);
  IF NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'Canonical roster authorization must continue after legacy roster removal';
  END IF;
END;
$canonical_only$;
ROLLBACK;

SELECT 'PASS: River Ways admin MFA enrollment, legacy compatibility, AAL2 and UUID spoofing boundaries' AS result;
