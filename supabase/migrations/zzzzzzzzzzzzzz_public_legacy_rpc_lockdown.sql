-- These SECURITY DEFINER RPCs are not referenced by the current frontend.
-- Their old public grants expose either a raw invite row/token, appointment
-- details by a short booking reference, or a business profile without the
-- membership guard intended by zz_rpc_tenant_guards_closure.sql.
-- Keep them out of the browser API until their product contracts are rebuilt
-- with explicit publication/authorization controls and a least-data response.
DO $$
DECLARE
  signature TEXT;
  fn REGPROCEDURE;
BEGIN
  FOREACH signature IN ARRAY ARRAY[
    'public.get_public_profile(uuid)',
    'public.get_portal_invitation(text)',
    'public.get_appointment_by_reference(text)'
  ] LOOP
    fn := to_regprocedure(signature);
    IF fn IS NOT NULL THEN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn);
    END IF;
  END LOOP;
END;
$$;

NOTIFY pgrst, 'reload schema';
