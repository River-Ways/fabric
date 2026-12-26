-- Close the anonymous/no-JWT bypass in the canonical tenant guard helpers.
--
-- SECURITY MODEL
-- A missing JWT subject is not proof of a trusted internal caller. PostgREST
-- can execute functions as anon/authenticated without a subject. The old
-- helpers treated that state as trusted, which made every SECURITY DEFINER
-- function relying on them potentially bypass its tenant/role check.
--
-- Trusted no-JWT execution is now limited to direct trusted database sessions
-- (postgres/supabase_admin/service_role) whose active role is also trusted.
-- API requests with a verified service_role JWT remain trusted. All other
-- missing-subject or malformed-claims cases fail closed.
--
-- This migration intentionally sorts after the previous z-prefix closures so
-- it is authoritative on both fresh migration replay and already-migrated DBs.

CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_claims_text text;
  v_claims jsonb;
  v_sub text;
  v_jwt_role text;
  v_legacy_sub text;
  v_legacy_role text;
  v_db_role text;
BEGIN
  IF p_business_id IS NULL THEN
    RETURN false;
  END IF;

  v_claims_text := NULLIF(current_setting('request.jwt.claims', true), '');
  IF v_claims_text IS NOT NULL THEN
    BEGIN
      v_claims := v_claims_text::jsonb;
    EXCEPTION WHEN OTHERS THEN
      RETURN false;
    END;
    v_sub := NULLIF(v_claims->>'sub', '');
    v_jwt_role := NULLIF(v_claims->>'role', '');

    IF v_jwt_role = 'service_role' THEN
      RETURN true;
    END IF;

    -- A present claims object without a subject is an unauthenticated request,
    -- not an internal execution context.
    IF v_sub IS NULL THEN
      RETURN false;
    END IF;
  ELSE
    v_legacy_sub := NULLIF(current_setting('request.jwt.claim.sub', true), '');
    v_legacy_role := NULLIF(current_setting('request.jwt.claim.role', true), '');

    IF v_legacy_role = 'service_role' THEN
      RETURN true;
    END IF;

    IF v_legacy_sub IS NULL THEN
      v_db_role := COALESCE(NULLIF(current_setting('role', true), ''), 'none');
      IF v_legacy_role IS NULL
         AND session_user IN ('postgres', 'supabase_admin', 'service_role')
         AND v_db_role IN ('none', 'postgres', 'supabase_admin', 'service_role') THEN
        RETURN true;
      END IF;
      RETURN false;
    END IF;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = p_business_id
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_claims_text text;
  v_claims jsonb;
  v_sub text;
  v_jwt_role text;
  v_legacy_sub text;
  v_legacy_role text;
  v_db_role text;
BEGIN
  IF p_business_id IS NULL OR p_roles IS NULL OR cardinality(p_roles) = 0 THEN
    RETURN false;
  END IF;

  v_claims_text := NULLIF(current_setting('request.jwt.claims', true), '');
  IF v_claims_text IS NOT NULL THEN
    BEGIN
      v_claims := v_claims_text::jsonb;
    EXCEPTION WHEN OTHERS THEN
      RETURN false;
    END;
    v_sub := NULLIF(v_claims->>'sub', '');
    v_jwt_role := NULLIF(v_claims->>'role', '');

    IF v_jwt_role = 'service_role' THEN
      RETURN true;
    END IF;

    IF v_sub IS NULL THEN
      RETURN false;
    END IF;
  ELSE
    v_legacy_sub := NULLIF(current_setting('request.jwt.claim.sub', true), '');
    v_legacy_role := NULLIF(current_setting('request.jwt.claim.role', true), '');

    IF v_legacy_role = 'service_role' THEN
      RETURN true;
    END IF;

    IF v_legacy_sub IS NULL THEN
      v_db_role := COALESCE(NULLIF(current_setting('role', true), ''), 'none');
      IF v_legacy_role IS NULL
         AND session_user IN ('postgres', 'supabase_admin', 'service_role')
         AND v_db_role IN ('none', 'postgres', 'supabase_admin', 'service_role') THEN
        RETURN true;
      END IF;
      RETURN false;
    END IF;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
      AND cs.role = ANY(p_roles)
  );
END;
$function$;

-- Guardrail: ensure the effective helper definitions retain fail-closed
-- no-subject handling and a narrowly scoped trusted-session exception.
DO $verify$
DECLARE
  v_member_def text;
  v_role_def text;
BEGIN
  v_member_def := pg_get_functiondef('public.is_business_member(uuid)'::regprocedure);
  v_role_def := pg_get_functiondef('public.has_business_role(uuid,text[])'::regprocedure);

  IF v_member_def NOT LIKE '%request.jwt.claims%'
     OR v_member_def NOT LIKE '%RETURN false%'
     OR v_member_def NOT LIKE '%session_user IN%' THEN
    RAISE EXCEPTION 'is_business_member no-JWT guard is incomplete';
  END IF;

  IF v_role_def NOT LIKE '%request.jwt.claims%'
     OR v_role_def NOT LIKE '%RETURN false%'
     OR v_role_def NOT LIKE '%session_user IN%' THEN
    RAISE EXCEPTION 'has_business_role no-JWT guard is incomplete';
  END IF;
END;
$verify$;
