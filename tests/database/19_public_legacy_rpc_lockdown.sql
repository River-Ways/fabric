-- Public API regression: stale SECURITY DEFINER functions must not be
-- callable by browser roles until they have explicit safe product contracts.
--
-- Existence is NOT asserted. The containment migration
-- (zzzzzzzzzzzzzz_public_legacy_rpc_lockdown.sql) guards every revoke with
-- `IF fn IS NOT NULL`, and at least one of these legacy RPCs
-- (get_appointment_by_reference) has no CREATE FUNCTION in the migration chain
-- -- it exists only on environments where it was created out of band. Demanding
-- existence made this suite fail on a fresh replay for a function the repository
-- never defines, which is not a security finding. What matters is the privilege
-- contract: a browser role must never hold EXECUTE, and service_role must.
DO $$
DECLARE
  sig TEXT;
  fn REGPROCEDURE;
  checked INT := 0;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.get_public_profile(uuid)',
    'public.get_portal_invitation(text)',
    'public.get_appointment_by_reference(text)'
  ] LOOP
    fn := to_regprocedure(sig);
    IF fn IS NULL THEN
      RAISE NOTICE 'skip: legacy RPC not present in this schema: %', sig;
      CONTINUE;
    END IF;
    IF has_function_privilege('anon', fn, 'EXECUTE')
       OR has_function_privilege('authenticated', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: browser role can execute legacy RPC: %', sig;
    END IF;
    IF NOT has_function_privilege('service_role', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: service_role grant missing from legacy RPC: %', sig;
    END IF;
    checked := checked + 1;
  END LOOP;
  IF checked = 0 THEN
    RAISE EXCEPTION 'FAIL: none of the legacy RPCs are present; the containment contract cannot be verified';
  END IF;
  RAISE NOTICE 'PASS: % legacy public RPC(s) present and not browser-callable', checked;
END;
$$;
