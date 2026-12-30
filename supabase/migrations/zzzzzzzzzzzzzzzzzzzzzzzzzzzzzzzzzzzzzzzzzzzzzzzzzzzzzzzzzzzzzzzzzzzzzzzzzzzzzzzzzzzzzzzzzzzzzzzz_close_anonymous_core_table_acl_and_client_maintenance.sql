-- Close the residual direct client-table grants on core business surfaces.
--
-- Root cause: 998_create_all_missing_tables.sql runs late in lexical migration
-- order and grants broad DML to authenticated on every public table. The live
-- production ACL inventory also found explicit anon grants on appointments,
-- businesses, services and user_xp. RLS remains the row boundary, but direct
-- anon grants on tenant and user-owned tables are unnecessary and conflict
-- with tests/database/45_public_booking_surface_lockdown.sql.
--
-- This migration changes privileges only. It does not alter RLS policies,
-- rows, business signup flows, public booking RPC grants, or service_role ACLs.
-- The three narrow public booking RPCs remain the only anonymous booking entry
-- points; anon table access is not required for those SECURITY DEFINER RPCs.

DO $migration$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'appointments',
    'businesses',
    'clients',
    'services',
    'staff',
    'user_xp'
  ] LOOP
    IF to_regclass(format('public.%I', v_table)) IS NULL THEN
      RAISE EXCEPTION 'core ACL closure expected public.% to exist', v_table;
    END IF;

    EXECUTE format('REVOKE ALL PRIVILEGES ON TABLE public.%I FROM anon', v_table);
  END LOOP;

  -- PostgreSQL 17 includes MAINTAIN. Authenticated application users need
  -- ordinary row CRUD, not table maintenance, trigger creation or references.
  REVOKE TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
    ON TABLE public.businesses, public.user_xp
    FROM authenticated;
END
$migration$;

DO $assert$
DECLARE
  v_table text;
  v_privilege text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'appointments',
    'businesses',
    'clients',
    'services',
    'staff',
    'user_xp'
  ] LOOP
    FOREACH v_privilege IN ARRAY ARRAY[
      'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE',
      'REFERENCES', 'TRIGGER', 'MAINTAIN'
    ] LOOP
      IF has_table_privilege('anon', format('public.%I', v_table), v_privilege) THEN
        RAISE EXCEPTION 'anon retains % on public.%', v_privilege, v_table;
      END IF;
    END LOOP;
  END LOOP;

  FOREACH v_table IN ARRAY ARRAY['businesses', 'user_xp'] LOOP
    FOREACH v_privilege IN ARRAY ARRAY['TRUNCATE', 'REFERENCES', 'TRIGGER', 'MAINTAIN'] LOOP
      IF has_table_privilege('authenticated', format('public.%I', v_table), v_privilege) THEN
        RAISE EXCEPTION 'authenticated retains unnecessary % on public.%', v_privilege, v_table;
      END IF;
    END LOOP;
  END LOOP;

  -- The authenticated user_xp CRUD contract is deliberately preserved.
  IF NOT has_table_privilege('authenticated', 'public.user_xp', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated user_xp CRUD privileges were not preserved';
  END IF;

  -- Public booking remains available through its narrowly scoped RPC surface.
  IF NOT has_function_privilege(
    'anon',
    'public.get_public_booking_page(text)',
    'EXECUTE'
  ) OR NOT has_function_privilege(
    'anon',
    'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)',
    'EXECUTE'
  ) OR NOT has_function_privilege(
    'anon',
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anonymous public-booking RPC execution was not preserved';
  END IF;
END
$assert$;
