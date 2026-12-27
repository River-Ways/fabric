-- River Ways authorization function contract.
-- The client-callable gate must be self-scoped: callers may only ask whether
-- the current authenticated actor is a River Ways administrator. A UUID
-- parameter would let any authenticated user probe another user's admin
-- membership, so the canonical client RPC must have no caller-supplied args.
--
-- This is a schema contract test. It does not read or mutate customer rows.

BEGIN;

DO $$
DECLARE
  v_oid oid;
  v_count integer;
  v_args text;
  v_config text[];
BEGIN
  SELECT count(*)
    INTO v_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'is_riverways_admin';

  IF v_count <> 1 THEN
    RAISE EXCEPTION
      'Expected exactly one public.is_riverways_admin overload; found %',
      v_count;
  END IF;

  SELECT p.oid,
         pg_get_function_identity_arguments(p.oid),
         p.proconfig
    INTO v_oid, v_args, v_config
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'is_riverways_admin';

  IF coalesce(v_args, '') <> '' THEN
    RAISE EXCEPTION
      'is_riverways_admin must not accept caller-supplied identity arguments; found: %',
      v_args;
  END IF;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_oid) THEN
    RAISE EXCEPTION 'is_riverways_admin must remain SECURITY DEFINER';
  END IF;

  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must be able to call its own admin-status gate';
  END IF;

  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not be able to call is_riverways_admin';
  END IF;

  IF v_config IS NULL
     OR NOT EXISTS (
       SELECT 1
       FROM unnest(v_config) WITH ORDINALITY AS c(setting, ord)
       WHERE c.setting LIKE 'search_path=%'
         AND c.setting LIKE '%pg_temp'
     ) THEN
    RAISE EXCEPTION
      'is_riverways_admin must set an explicit search_path with pg_temp last';
  END IF;
END;
$$;

ROLLBACK;
