\set ON_ERROR_STOP on

-- The effective privilege check catches inherited PUBLIC grants as well as
-- direct grants. Keep USAGE intact so legitimate table/RPC access still works.
DO $test$
BEGIN
  IF has_schema_privilege('anon', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'anon can create objects in public';
  END IF;
  IF has_schema_privilege('authenticated', 'public', 'CREATE') THEN
    RAISE EXCEPTION 'authenticated can create objects in public';
  END IF;
  IF NOT has_schema_privilege('anon', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'anon cannot use public schema';
  END IF;
  IF NOT has_schema_privilege('authenticated', 'public', 'USAGE') THEN
    RAISE EXCEPTION 'authenticated cannot use public schema';
  END IF;
END
$test$;

SELECT 'PUBLIC SCHEMA CREATE LOCKDOWN PASS' AS result;
