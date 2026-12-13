-- Public booking availability must not expose appointment rows or cross-business data.
-- Run after the full migration chain on the CI Postgres shim and on a test Supabase DB.

BEGIN;

DO $$
DECLARE
  v_public_rpc OID := to_regprocedure(
    'public.get_public_booking_availability(text,timestamp with time zone,timestamp with time zone,uuid)'
  );
  v_private_rpc OID := to_regprocedure(
    'private.get_public_booking_availability_impl(text,timestamp with time zone,timestamp with time zone,uuid)'
  );
  v_private_policy_helper OID := to_regprocedure('private.can_access_business(uuid)');
  v_private_config TEXT;
BEGIN
  IF v_public_rpc IS NULL OR v_private_rpc IS NULL OR v_private_policy_helper IS NULL THEN
    RAISE EXCEPTION 'public booking availability RPC or private helper is missing';
  END IF;

  IF has_table_privilege('anon', 'public.appointments', 'SELECT') THEN
    RAISE EXCEPTION 'anon still has table-level SELECT on appointments';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_attribute a
    WHERE a.attrelid = 'public.appointments'::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped
      AND has_column_privilege('anon', a.attrelid, a.attnum, 'SELECT')
  ) THEN
    RAISE EXCEPTION 'anon still has column-level SELECT on appointments';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'appointments'
      AND policyname = 'public_booking_availability_read'
  ) THEN
    RAISE EXCEPTION 'broad public appointment availability policy remains';
  END IF;

  IF NOT has_function_privilege('anon', v_public_rpc, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon cannot execute the public booking availability wrapper';
  END IF;

  IF NOT has_function_privilege('anon', v_private_rpc, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon cannot execute the scoped private availability helper';
  END IF;

  IF NOT has_schema_privilege('anon', 'private', 'USAGE') THEN
    RAISE EXCEPTION 'anon lacks the private schema usage required by the invoker wrapper';
  END IF;

  IF NOT has_function_privilege('authenticated', v_private_policy_helper, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated lost access to the private tenant-policy helper';
  END IF;

  IF has_function_privilege('anon', v_private_policy_helper, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon gained access to the unrelated private tenant-policy helper';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid = v_public_rpc) THEN
    RAISE EXCEPTION 'public booking wrapper must remain SECURITY INVOKER';
  END IF;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_private_rpc) THEN
    RAISE EXCEPTION 'private availability implementation must remain SECURITY DEFINER';
  END IF;

  SELECT array_to_string(proconfig, ',')
  INTO v_private_config
  FROM pg_proc
  WHERE oid = v_private_rpc;

  IF v_private_config IS NULL
     OR v_private_config NOT LIKE '%search_path=pg_catalog, public, pg_temp%' THEN
    RAISE EXCEPTION 'private availability helper is missing its restricted search_path';
  END IF;

  RAISE NOTICE 'ok - anonymous appointment table and column reads are revoked';
  RAISE NOTICE 'ok - public wrapper is invoker-rights and delegates to a scoped private helper';
  RAISE NOTICE 'ok - unrelated private tenant helper remains authenticated-only';
END
$$;

-- Exercise the API as the actual anonymous role, not as the migration owner.
SET LOCAL ROLE anon;

DO $$
DECLARE
  v_count INTEGER;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_public_booking_availability(
    'no-such-public-booking-business',
    date_trunc('day', now()),
    date_trunc('day', now()) + interval '24 hours',
    NULL
  );

  IF v_count <> 0 THEN
    RAISE EXCEPTION 'unknown public booking slug returned availability rows';
  END IF;

  BEGIN
    PERFORM 1
    FROM public.get_public_booking_availability(
      'no-such-public-booking-business',
      date_trunc('day', now()),
      date_trunc('day', now()) + interval '1 hour',
      NULL
    );
    RAISE EXCEPTION 'availability RPC accepted a non-day-bounded interval';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      RAISE NOTICE 'ok - invalid availability range is rejected';
  END;

  BEGIN
    PERFORM 1 FROM public.appointments LIMIT 1;
    RAISE EXCEPTION 'anon unexpectedly read the appointments table directly';
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok - direct anonymous appointment SELECT is denied';
  END;
END
$$;

ROLLBACK;
