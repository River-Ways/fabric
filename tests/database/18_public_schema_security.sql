-- Public API base tables must use RLS and expose no direct anon table grants.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_unprotected text[];
  v_anon_grants text[];
BEGIN
  SELECT array_agg(format('%I.%I', n.nspname, c.relname) ORDER BY c.relname)
    INTO v_unprotected
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND NOT c.relrowsecurity;

  IF COALESCE(cardinality(v_unprotected), 0) > 0 THEN
    RAISE EXCEPTION 'public tables without RLS: %', array_to_string(v_unprotected, ', ');
  END IF;

  SELECT array_agg(format('%I.%I', n.nspname, c.relname) ORDER BY c.relname)
    INTO v_anon_grants
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND (
      has_table_privilege('anon', c.oid, 'SELECT')
      OR has_table_privilege('anon', c.oid, 'INSERT')
      OR has_table_privilege('anon', c.oid, 'UPDATE')
      OR has_table_privilege('anon', c.oid, 'DELETE')
    );

  IF COALESCE(cardinality(v_anon_grants), 0) > 0 THEN
    RAISE EXCEPTION 'anonymous table grants remain in public schema: %', array_to_string(v_anon_grants, ', ');
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('businesses', 'services', 'staff', 'appointments', 'clients', 'user_xp')
      AND 'public'::name = ANY(roles)
  ) THEN
    RAISE EXCEPTION 'tenant-facing tables retain policies scoped to PUBLIC';
  END IF;
END;
$$;

SELECT 'public schema RLS and anonymous privilege assertions passed' AS result;
