-- Public booking must use scoped SECURITY DEFINER projections, never direct
-- anonymous reads/writes of tenant booking tables.
BEGIN;

DO $verify$
DECLARE
  v_policy text;
BEGIN
  IF has_table_privilege('anon', 'public.appointments', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'INSERT')
     OR has_table_privilege('anon', 'public.businesses', 'SELECT')
     OR has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE')
     OR has_table_privilege('anon', 'public.services', 'SELECT')
     OR has_table_privilege('anon', 'public.staff', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: anonymous role retains direct access to a tenant booking table';
  END IF;

  FOREACH v_policy IN ARRAY ARRAY[
    'clients_public_update',
    'clients_public_insert',
    'appointments_public_select_by_ref',
    'appointments_public_insert'
  ] LOOP
    IF EXISTS (
      SELECT 1 FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename IN ('clients', 'appointments')
        AND policyname = v_policy
    ) THEN
      RAISE EXCEPTION 'FAIL: legacy anonymous booking policy % remains', v_policy;
    END IF;
  END LOOP;

  IF NOT has_function_privilege('anon', 'public.get_public_booking_page(text)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_booking_availability(text,uuid,date,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anonymous public booking RPC grant is missing';
  END IF;

  IF (
    SELECT count(*) FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('get_public_booking_page','get_public_booking_availability','book_appointment_by_slug')
      AND p.prosecdef
      AND p.proconfig::text ILIKE '%search_path=%pg_temp%'
  ) <> 3 THEN
    RAISE EXCEPTION 'FAIL: all three public booking RPCs must be SECURITY DEFINER with an explicit search_path';
  END IF;

  IF public.get_public_booking_page('no-such-public-booking-page') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: unknown booking slug returned tenant data';
  END IF;

  IF public.get_public_booking_availability('no-such-public-booking-page',
       '00000000-0000-0000-0000-000000000000'::uuid, current_date, NULL) <> '[]'::jsonb THEN
    RAISE EXCEPTION 'FAIL: unknown booking slug returned availability data';
  END IF;

  RAISE NOTICE 'PASS: public booking is RPC-scoped; anonymous tenant-table privileges and legacy policies are closed';
END
$verify$;

ROLLBACK;
