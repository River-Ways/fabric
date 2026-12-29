-- P0 authorization correction: an explicit JWT identity must take precedence
-- over the database owner role. The previous trusted-internal guard allowed
-- session_user='postgres' to bypass membership even when the request carried
-- an anonymous browser JWT with no subject.
--
-- Internal bypass is now limited to a genuinely no-JWT database session or an
-- explicit service_role JWT. Anonymous and malformed/incomplete browser JWTs
-- are denied before is_business_member() can treat a NULL auth.uid() as an
-- internal caller.

CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_claims_text text := NULLIF(current_setting('request.jwt.claims', true), '');
  v_claims jsonb;
  v_role text;
  v_sub text;
  v_jwt_present boolean := false;
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_claims_text IS NOT NULL THEN
    BEGIN
      v_claims := v_claims_text::jsonb;
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
    END;
    v_role := NULLIF(v_claims ->> 'role', '');
    v_sub := NULLIF(v_claims ->> 'sub', '');
  ELSE
    v_role := NULLIF(current_setting('request.jwt.claim.role', true), '');
    v_sub := NULLIF(current_setting('request.jwt.claim.sub', true), '');
  END IF;

  v_jwt_present := v_claims_text IS NOT NULL OR v_role IS NOT NULL OR v_sub IS NOT NULL;

  IF v_jwt_present THEN
    -- Never let an explicit browser JWT inherit the DB owner's privileges.
    IF v_role = 'anon' THEN
      RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
    END IF;

    -- A service-role JWT is the explicit trusted server identity.
    IF v_role = 'service_role' THEN
      RETURN;
    END IF;

    -- An authenticated JWT without a subject is not a server-side session.
    IF v_sub IS NULL THEN
      RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
    END IF;
  ELSE
    -- Only a genuinely no-JWT internal database session may bypass membership.
    IF session_user IN ('postgres', 'supabase_admin', 'service_role')
       OR current_user IN ('postgres', 'supabase_admin', 'service_role') THEN
      RETURN;
    END IF;

    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;

-- Migration-time regression proof: the database owner must not turn an
-- anonymous JWT into an internal caller; explicit service_role remains trusted.
DO $$
DECLARE
  v_previous_claims text := current_setting('request.jwt.claims', true);
BEGIN
  PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
  BEGIN
    PERFORM public.assert_business_access(gen_random_uuid());
    RAISE EXCEPTION 'anonymous JWT unexpectedly passed internal authorization';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  PERFORM public.assert_business_access(gen_random_uuid());

  PERFORM set_config('request.jwt.claims', COALESCE(v_previous_claims, ''), true);
END;
$$;

DO $$
BEGIN
  IF to_regprocedure('public.assert_business_access(uuid)') IS NULL THEN
    RAISE EXCEPTION 'JWT-precedence closure: assert_business_access is missing';
  END IF;
  IF has_function_privilege('anon', 'public.assert_business_access(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'JWT-precedence closure: anon can execute assert_business_access';
  END IF;
END;
$$;
