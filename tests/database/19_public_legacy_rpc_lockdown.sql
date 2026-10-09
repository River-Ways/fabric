-- Public API regression: stale SECURITY DEFINER functions must not be
-- callable by browser roles until they have explicit safe product contracts.
DO $$
DECLARE
  sig TEXT;
  fn REGPROCEDURE;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.get_public_profile(uuid)',
    'public.get_portal_invitation(text)',
    'public.get_appointment_by_reference(text)'
  ] LOOP
    fn := to_regprocedure(sig);
    IF fn IS NULL THEN
      RAISE EXCEPTION 'FAIL: expected legacy RPC is missing from the schema: %', sig;
    END IF;
    IF has_function_privilege('anon', fn, 'EXECUTE')
       OR has_function_privilege('authenticated', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: browser role can execute legacy RPC: %', sig;
    END IF;
    IF NOT has_function_privilege('service_role', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: service_role grant missing from legacy RPC: %', sig;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: legacy public RPCs are not browser-callable';
END;
$$;
