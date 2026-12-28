-- Permit trusted internal callers to perform tenant-scoped work without a
-- browser JWT while keeping anonymous and non-member browser calls denied.
--
-- SECURITY DEFINER RPCs execute with their owner as current_user, so current_user
-- alone cannot distinguish an internal job from a browser caller. Use the
-- original session role plus the PostgREST JWT role claim instead.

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

  -- Service-role requests are trusted internal operations. Direct database
  -- maintenance/cron sessions with no JWT are also trusted by their original
  -- connection role, not by the SECURITY DEFINER current_user.
  IF v_jwt_role = 'service_role' THEN
    RETURN;
  END IF;

  IF v_jwt_role = '' AND auth.uid() IS NULL AND session_user IN ('postgres', 'supabase_admin') THEN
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
