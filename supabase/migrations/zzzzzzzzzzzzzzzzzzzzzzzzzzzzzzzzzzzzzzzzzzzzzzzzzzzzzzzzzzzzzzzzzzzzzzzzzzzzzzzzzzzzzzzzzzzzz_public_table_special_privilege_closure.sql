-- Close non-row-scoped table privileges left by the legacy 041 GRANT ALL.
--
-- RLS does not apply to TRUNCATE. TRIGGER, REFERENCES and (Postgres 17+)
-- MAINTAIN are also not normal row operations and are not required by browser
-- clients. Keep the existing DML grants/policies unchanged; service_role and
-- database owners retain their administrative access.
BEGIN;

DO $closure$
DECLARE
  v_table record;
  v_offender text;
  v_pg_version integer := current_setting('server_version_num')::integer;
BEGIN
  -- Prevent future public tables created by postgres from inheriting these
  -- special privileges for browser-facing roles.
  -- Revoke both global and public-schema defaults. A schema-scoped revoke
  -- cannot cancel privileges granted by a global default ACL.
  EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE postgres
           REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLES
           FROM PUBLIC, anon, authenticated';
  IF v_pg_version >= 170000 THEN
    EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE postgres
             REVOKE MAINTAIN ON TABLES FROM PUBLIC, anon, authenticated';
  END IF;
  EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
           REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLES
           FROM PUBLIC, anon, authenticated';

  IF v_pg_version >= 170000 THEN
    EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
             REVOKE MAINTAIN ON TABLES FROM PUBLIC, anon, authenticated';
  END IF;

  -- Supabase-managed supabase_admin has its own default ACLs. The
  -- migration role postgres is not a member of supabase_admin, so it cannot
  -- safely rewrite that managed role's defaults. Keep application public
  -- tables owned by postgres; fail closed if a managed-role table appears.
  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_offender
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    JOIN pg_roles owner_role ON owner_role.oid = c.relowner
   WHERE n.nspname = 'public'
     AND c.relkind IN ('r', 'p')
     AND owner_role.rolname = 'supabase_admin';
  IF v_offender IS NOT NULL THEN
    RAISE EXCEPTION 'Review supabase_admin-owned public tables before release; default ACLs are managed outside the postgres migration role: %', v_offender;
  END IF;

  -- These two legacy tables have no anonymous write policy. Their
  -- authenticated business flows are already scoped by RLS or trusted RPCs.
  IF to_regclass('public.businesses') IS NOT NULL THEN
    REVOKE INSERT, UPDATE, DELETE ON TABLE public.businesses FROM anon;
  END IF;
  IF to_regclass('public.user_xp') IS NOT NULL THEN
    REVOKE INSERT, UPDATE, DELETE ON TABLE public.user_xp FROM anon;
  END IF;

  FOR v_table IN
    SELECT c.relname
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r', 'p')
  LOOP
    EXECUTE format(
      'REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE public.%I FROM PUBLIC, anon, authenticated',
      v_table.relname
    );
    IF v_pg_version >= 170000 THEN
      EXECUTE format(
        'REVOKE MAINTAIN ON TABLE public.%I FROM PUBLIC, anon, authenticated',
        v_table.relname
      );
    END IF;
  END LOOP;

  SELECT string_agg(
    format(
      '%I (anon truncate=%s, authenticated truncate=%s, anon trigger=%s, authenticated trigger=%s)',
      c.relname,
      has_table_privilege('anon', c.oid, 'TRUNCATE'),
      has_table_privilege('authenticated', c.oid, 'TRUNCATE'),
      has_table_privilege('anon', c.oid, 'TRIGGER'),
      has_table_privilege('authenticated', c.oid, 'TRIGGER')
    ),
    '; ' ORDER BY c.relname
  )
  INTO v_offender
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND (
      has_table_privilege('anon', c.oid, 'TRUNCATE')
      OR has_table_privilege('authenticated', c.oid, 'TRUNCATE')
      OR has_table_privilege('anon', c.oid, 'TRIGGER')
      OR has_table_privilege('authenticated', c.oid, 'TRIGGER')
      OR has_table_privilege('anon', c.oid, 'REFERENCES')
      OR has_table_privilege('authenticated', c.oid, 'REFERENCES')
    );

  IF v_offender IS NOT NULL THEN
    RAISE EXCEPTION 'Client special table privileges remain after closure: %', v_offender;
  END IF;

  IF v_pg_version >= 170000 THEN
    SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_offender
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r', 'p')
      AND (
        has_table_privilege('anon', c.oid, 'MAINTAIN')
        OR has_table_privilege('authenticated', c.oid, 'MAINTAIN')
      );
    IF v_offender IS NOT NULL THEN
      RAISE EXCEPTION 'Client MAINTAIN privileges remain after closure: %', v_offender;
    END IF;
  END IF;

  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
  INTO v_offender
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('r', 'p')
    AND (
      has_table_privilege('anon', c.oid, 'INSERT')
      OR has_table_privilege('anon', c.oid, 'UPDATE')
      OR has_table_privilege('anon', c.oid, 'DELETE')
    );
  IF v_offender IS NOT NULL THEN
    RAISE EXCEPTION 'Anonymous direct DML grants remain on public tables: %', v_offender;
  END IF;

  IF NOT has_table_privilege('service_role', 'public.businesses', 'TRUNCATE') THEN
    RAISE EXCEPTION 'service_role lost its administrative TRUNCATE positive control';
  END IF;
END;
$closure$;

COMMIT;
