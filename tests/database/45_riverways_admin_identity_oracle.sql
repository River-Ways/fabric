-- River Ways authorization function contract.
-- The client-callable gate must be self-scoped: callers may only ask whether
-- the current authenticated actor is a River Ways administrator. A UUID
-- parameter would let any authenticated user probe another user's admin
-- membership. If a UUID overload is retained for internal compatibility, its
-- authenticated path must bind the requested UUID to auth.uid().
--
-- This is a schema contract test. It does not read or mutate customer rows.

BEGIN;

DO $$
DECLARE
  v_oid oid;
  v_count integer;
  v_args text;
  v_config text[];
  v_definition text;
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
         p.proconfig,
         pg_get_functiondef(p.oid)
    INTO v_oid, v_args, v_config, v_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'is_riverways_admin';

  IF coalesce(v_args, '') NOT IN ('', 'p_user_id uuid') THEN
    RAISE EXCEPTION
      'Unexpected is_riverways_admin identity arguments: %',
      v_args;
  END IF;

  IF v_args = 'p_user_id uuid'
     AND (
       position('auth.uid() is null' IN lower(v_definition)) = 0
       OR position('p_user_id = auth.uid()' IN lower(v_definition)) = 0
     ) THEN
    RAISE EXCEPTION
      'UUID overload must allow non-authenticated service-role context only and bind authenticated requests to auth.uid()';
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
