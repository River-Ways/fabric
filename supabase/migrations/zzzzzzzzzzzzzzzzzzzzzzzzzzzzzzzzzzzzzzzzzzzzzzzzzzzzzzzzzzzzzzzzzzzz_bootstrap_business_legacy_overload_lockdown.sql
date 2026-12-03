-- Final-order closure for the historical caller-controlled bootstrap overload.
-- 001_initial_schema.sql created a four-argument SECURITY DEFINER function
-- accepting caller-supplied identity data. The canonical three-argument
-- function is auth.uid()-bound; the old overload is retained only for trusted
-- server-side compatibility and must never be browser-callable.
DO $bootstrap_legacy_rpc$
DECLARE
  v_signature constant text := 'public.bootstrap_business(text,text,text,text)';
  v_oid oid := to_regprocedure(v_signature);
BEGIN
  IF v_oid IS NOT NULL THEN
    EXECUTE format(
      'REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      v_oid::regprocedure
    );
    EXECUTE format(
      'GRANT EXECUTE ON FUNCTION %s TO service_role',
      v_oid::regprocedure
    );

    IF has_function_privilege('anon', v_oid, 'EXECUTE')
       OR has_function_privilege('authenticated', v_oid, 'EXECUTE')
       OR has_function_privilege('PUBLIC', v_oid, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'legacy bootstrap_business overload is not service-role-only';
    END IF;
  END IF;
END
$bootstrap_legacy_rpc$;
