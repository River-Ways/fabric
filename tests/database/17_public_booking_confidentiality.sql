-- Public booking confidentiality regression.
\set ON_ERROR_STOP on
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'appointments'
      AND policyname = 'appointments_public_select_by_ref'
  ) THEN
    RAISE EXCEPTION 'public appointment SELECT policy remains installed';
  END IF;

  IF has_table_privilege('anon', 'public.appointments', 'SELECT') THEN
    RAISE EXCEPTION 'anon can still SELECT appointment rows';
  END IF;
  IF has_table_privilege('anon', 'public.appointments', 'INSERT') THEN
    RAISE EXCEPTION 'anon can still INSERT appointment rows directly';
  END IF;
  IF has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE') THEN
    RAISE EXCEPTION 'anon retains direct client table write access';
  END IF;
  IF has_table_privilege('anon', 'public.businesses', 'SELECT')
     OR has_table_privilege('anon', 'public.services', 'SELECT')
     OR has_table_privilege('anon', 'public.staff', 'SELECT') THEN
    RAISE EXCEPTION 'anon retains direct tenant catalog table access';
  END IF;

  IF NOT has_function_privilege(
    'anon',
    'public.get_public_booking_catalog(text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon cannot execute public booking catalog RPC';
  END IF;
  IF NOT has_function_privilege(
    'anon',
    'public.get_public_booking_slot_availability(text,uuid,uuid,timestamptz[])',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon cannot execute public slot availability RPC';
  END IF;
  IF NOT has_function_privilege(
    'anon',
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'anon cannot execute public booking submission RPC';
  END IF;
END $$;

SELECT 'PASS: anonymous booking access is limited to scoped RPCs' AS result;
