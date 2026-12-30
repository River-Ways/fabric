-- Trusted server-side access for tenant-scoped internal RPC callers.
-- The existing guard documented this bypass but implemented only membership,
-- breaking no-JWT database triggers, cron and event-bus graph writes.
-- This 51-character z-prefix sorts after the current longest z-prefix.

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

  -- A real database session or an explicit service-role JWT may bypass
  -- membership. Browser anon/authenticated JWTs never qualify, including
  -- tokens with no subject.
  IF auth.uid() IS NULL
     AND (session_user = 'postgres' OR auth.role() = 'service_role') THEN
    RETURN;
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;

DO $$
BEGIN
  IF to_regprocedure('public.assert_business_access(uuid)') IS NULL THEN
    RAISE EXCEPTION 'trusted internal RPC access closure: guard is missing';
  END IF;
  IF has_function_privilege('anon', 'public.assert_business_access(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'trusted internal RPC access closure: anon can execute guard';
  END IF;
END;
$$;
