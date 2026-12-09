-- Public booking privacy contract.
-- Run after applying the migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/32_public_booking_rpc_privacy.sql

BEGIN;

DO $$
BEGIN
  IF has_table_privilege('anon', 'public.businesses', 'SELECT') THEN
    RAISE EXCEPTION 'anon must not read businesses directly';
  END IF;
  IF has_table_privilege('anon', 'public.clients', 'SELECT')
    OR has_table_privilege('anon', 'public.clients', 'INSERT')
    OR has_table_privilege('anon', 'public.clients', 'UPDATE') THEN
    RAISE EXCEPTION 'anon must not access clients directly';
  END IF;
  IF has_table_privilege('anon', 'public.services', 'SELECT') THEN
    RAISE EXCEPTION 'anon must not read services directly';
  END IF;
  IF has_table_privilege('anon', 'public.staff', 'SELECT') THEN
    RAISE EXCEPTION 'anon must not read staff directly';
  END IF;
  IF has_table_privilege('anon', 'public.appointments', 'SELECT')
    OR has_table_privilege('anon', 'public.appointments', 'INSERT') THEN
    RAISE EXCEPTION 'anon must not access appointments directly';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND ((tablename = 'clients' AND policyname IN ('clients_public_update', 'clients_public_insert'))
        OR (tablename = 'appointments' AND policyname IN ('appointments_public_select_by_ref', 'appointments_public_insert')))
  ) THEN
    RAISE EXCEPTION 'legacy broad anonymous booking policies must be removed';
  END IF;

  IF NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)', 'EXECUTE')
    OR NOT has_function_privilege('anon', 'public.get_public_booking_catalog_by_slug(text)', 'EXECUTE')
    OR NOT has_function_privilege('anon', 'public.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must have execute-only access to the scoped public booking RPCs';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    WHERE p.oid IN (
      'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure,
      'public.get_public_booking_catalog_by_slug(text)'::regprocedure,
      'public.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
    )
      AND (NOT p.prosecdef OR NOT ('search_path=pg_catalog, public, avenize_private' = ANY(COALESCE(p.proconfig, ARRAY[]::text[]))))
  ) THEN
    RAISE EXCEPTION 'public booking forwarding RPCs must be SECURITY DEFINER with a fixed search_path';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    WHERE p.oid IN (
      'avenize_private.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure,
      'avenize_private.get_public_booking_catalog_by_slug(text)'::regprocedure,
      'avenize_private.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
    )
      AND (p.prosecdef OR NOT ('search_path=pg_catalog, public' = ANY(COALESCE(p.proconfig, ARRAY[]::text[]))))
  ) THEN
    RAISE EXCEPTION 'private booking implementations must be SECURITY INVOKER with a fixed search_path';
  END IF;

  IF has_schema_privilege('anon', 'avenize_private', 'USAGE')
    OR has_function_privilege('anon', 'avenize_private.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)', 'EXECUTE')
    OR has_function_privilege('anon', 'avenize_private.get_public_booking_catalog_by_slug(text)', 'EXECUTE')
    OR has_function_privilege('anon', 'avenize_private.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not access the non-exposed booking implementation schema';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
    WHERE p.oid IN (
      'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure,
      'public.get_public_booking_catalog_by_slug(text)'::regprocedure,
      'public.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure,
      'avenize_private.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure,
      'avenize_private.get_public_booking_catalog_by_slug(text)'::regprocedure,
      'avenize_private.get_public_booking_availability_by_slug(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
    )
      AND acl.grantee = 0
      AND acl.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'public booking RPCs must not retain default PUBLIC execution';
  END IF;
END
$$;

ROLLBACK;
