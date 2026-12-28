-- Final override after the legacy zzzz tenant authorization closure.
-- The earlier closure redefines assert_business_access; keep trusted internal
-- callers working without allowing browser anon/authenticated requests to skip
-- business membership checks.

CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_jwt_role text := COALESCE(
    NULLIF(current_setting('request.jwt.claim.role', true), ''),
    NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    ''
  );
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_jwt_role = 'service_role' THEN
    RETURN;
  END IF;

  IF v_jwt_role = ''
     AND auth.uid() IS NULL
     AND session_user IN ('postgres', 'supabase_admin') THEN
    RETURN;
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
