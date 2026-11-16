-- Regression: the tenant RPC authorization closure must complete on replay.
-- Before the fix, zz_rpc_role_authorization_closure.sql aborted while changing
-- get_events_in_range(uuid,timestamptz,timestamptz)'s TABLE return type. That
-- prevented the later intelligence_capacity(uuid) guard from being installed.

DO $$
DECLARE
  v_oid oid := to_regprocedure('public.intelligence_capacity(uuid)');
  v_definition text;
  v_is_definer boolean;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'FAIL: public.intelligence_capacity(uuid) is missing';
  END IF;

  SELECT prosecdef INTO v_is_definer FROM pg_proc WHERE oid = v_oid;
  v_definition := pg_get_functiondef(v_oid);

  IF v_is_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: intelligence_capacity must retain its SECURITY DEFINER contract';
  END IF;

  IF position('is_business_member' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: intelligence_capacity is missing its tenant membership guard after replay';
  END IF;

  IF position('p_business_id' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: intelligence_capacity no longer exposes the expected business-scoped signature';
  END IF;

  RAISE NOTICE 'PASS: intelligence_capacity retains its tenant membership guard after replay';
END
$$;
