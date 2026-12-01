-- Permit trusted database-originated work without weakening browser tenant isolation.
--
-- The preceding tenant authorization closure correctly protects authenticated
-- callers, but it also routes internal event handlers through the same
-- membership predicate. A PostgreSQL-owned session (migrations, trusted
-- database jobs and internal integration tests) has no JWT subject and is not
-- a tenant member; rejecting it breaks event-derived graph writes.
--
-- Only a direct PostgreSQL-owned session or an explicit service-role JWT is
-- treated as trusted. A browser JWT with role=anon/authenticated and no subject
-- is still denied. Authenticated users with a subject must pass membership.
CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF auth.uid() IS NULL THEN
    IF session_user = 'postgres' OR COALESCE(auth.role(), '') = 'service_role' THEN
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

-- Keep PostgREST's schema cache in step with the corrected authorization helper.
NOTIFY pgrst, 'reload schema';
