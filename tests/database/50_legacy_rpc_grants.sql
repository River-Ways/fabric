-- Legacy SECURITY DEFINER writer RPCs that are not referenced by the current
-- product contract must remain server-only. These checks catch a blanket
-- GRANT EXECUTE ON ALL FUNCTIONS regression even when source heuristics miss it.
DO $$
DECLARE
  sig TEXT;
  fn REGPROCEDURE;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.approve_time_off(uuid)',
    'public.acknowledge_incident(uuid,text)',
    'public.resolve_incident(uuid,text,text)'
  ] LOOP
    fn := to_regprocedure(sig);
    IF fn IS NULL THEN
      RAISE EXCEPTION 'expected legacy RPC missing from migration chain: %', sig;
    END IF;

    IF has_function_privilege('anon', fn, 'EXECUTE')
       OR has_function_privilege('authenticated', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'legacy writer RPC remains browser-executable: %', sig;
    END IF;

    IF NOT has_function_privilege('service_role', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'service_role lost internal execution grant for %', sig;
    END IF;
  END LOOP;
END $$;
