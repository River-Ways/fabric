-- Preserve tenant authorization for browser callers while allowing the
-- explicitly intended server-side (no-JWT) event, trigger, cron and service
-- role callers through SECURITY DEFINER business RPCs.
--
-- The preceding tenant RPC closure documents this no-JWT contract, but its
-- assert_business_access implementation unconditionally calls
-- is_business_member(). That helper necessarily returns false when auth.uid()
-- is NULL, so internal event-bus work fails with NOT_AUTHORIZED. The
-- cross-module journey matrix reproduces this at link_entities().
--
-- Browser requests still carry a JWT subject and must prove active business
-- membership. anon/PUBLIC cannot reach this helper or the internal writer:
-- their EXECUTE grants are revoked by the preceding privilege closures.

CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_claims jsonb;
  v_subject text;
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_claims := coalesce(
    nullif(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;
  v_subject := coalesce(
    nullif(v_claims ->> 'sub', ''),
    nullif(current_setting('request.jwt.claim.sub', true), '')
  );

  -- No JWT subject is the trusted internal execution context for SECURITY
  -- DEFINER functions called by triggers, cron, webhooks and service-role
  -- Edge Functions. anon and PUBLIC are separately denied EXECUTE.
  IF v_subject IS NULL THEN
    RETURN;
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid)
  TO authenticated, service_role;

-- Prove the documented internal context is accepted during migration replay.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM public.assert_business_access('00000000-0000-4000-8000-000000000001'::uuid);
END;
$$;
