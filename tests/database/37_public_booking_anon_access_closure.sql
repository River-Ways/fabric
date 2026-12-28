-- Public booking must not require anonymous table privileges.
-- The browser uses only the scoped SECURITY DEFINER RPCs. This is a metadata
-- regression guard for the privilege boundary and the minimal availability
-- response; it complements the fresh-database behavioural migration checks.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_result text;
  v_page_def text;
  v_availability_def text;
  v_booking_def text;
  v_table text;
  v_privilege text;
BEGIN
  -- Public booking is RPC-only: anon must hold no direct table privilege
  -- on any tenant data table. Check every PostgreSQL table privilege because
  -- hosted Supabase defaults and legacy grants can differ by environment.
  FOR v_table, v_privilege IN
    SELECT t.table_name, p.privilege
    FROM (VALUES ('businesses'), ('services'), ('staff'), ('appointments'), ('clients')) AS t(table_name)
    CROSS JOIN (VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'),
                       ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) AS p(privilege)
  LOOP
    IF has_table_privilege('anon', format('public.%I', v_table), v_privilege) THEN
      RAISE EXCEPTION 'FAIL: anon retains % privilege on public.%', v_privilege, v_table;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: anonymous booking table privileges are closed';

  -- The three narrow RPCs are the only intended public entry points.
  IF NOT has_function_privilege('anon', 'public.get_public_booking_page(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon cannot execute public booking page RPC';
  END IF;
  IF NOT has_function_privilege('anon', 'public.get_public_booking_availability(text,uuid,timestamptz[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon cannot execute public availability RPC';
  END IF;
  IF NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon cannot execute public booking write RPC';
  END IF;
  RAISE NOTICE 'PASS: scoped public booking RPC execution is granted';

  -- Availability reveals only an ordinal and a boolean, never appointment rows.
  v_result := pg_get_function_result(
    'public.get_public_booking_availability(text,uuid,timestamptz[])'::regprocedure
  );
  IF v_result <> 'TABLE(slot_index integer, available boolean)' THEN
    RAISE EXCEPTION 'FAIL: availability RPC exposes unexpected result shape: %', v_result;
  END IF;

  v_availability_def := pg_get_functiondef(
    'public.get_public_booking_availability(text,uuid,timestamptz[])'::regprocedure
  );
  IF position('NOT EXISTS' IN upper(v_availability_def)) = 0
     OR position('public.appointments' IN v_availability_def) = 0 THEN
    RAISE EXCEPTION 'FAIL: availability RPC no longer evaluates appointment overlap';
  END IF;
  RAISE NOTICE 'PASS: availability RPC returns only slot booleans';

  -- The public catalogue is deliberately a JSON projection, not a table row.
  v_result := pg_get_function_result(
    'public.get_public_booking_page(text)'::regprocedure
  );
  IF v_result <> 'jsonb' THEN
    RAISE EXCEPTION 'FAIL: booking page RPC must return a JSON projection, got %', v_result;
  END IF;

  -- Staff IDs supplied by a caller must belong to the slug's tenant.
  v_booking_def := pg_get_functiondef(
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure
  );
  IF position('st.business_id = v_business_id' IN v_booking_def) = 0 THEN
    RAISE EXCEPTION 'FAIL: booking write RPC lacks tenant-scoped staff validation';
  END IF;
  RAISE NOTICE 'PASS: public booking write validates staff tenant ownership';

  IF position('pg_advisory_xact_lock' IN v_booking_def) = 0
     OR position('pg_advisory_xact_lock' IN v_booking_def) > position('IF EXISTS (' IN v_booking_def) THEN
    RAISE EXCEPTION 'FAIL: booking write RPC must serialize before its overlap check';
  END IF;
  RAISE NOTICE 'PASS: concurrent booking writes are serialized before overlap checks';

  -- The broad legacy policies must not be recreated under their old names.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('clients', 'appointments')
      AND policyname IN (
        'clients_public_update',
        'clients_public_insert',
        'appointments_public_select_by_ref',
        'appointments_public_insert'
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: a legacy broad public booking policy was recreated';
  END IF;
  RAISE NOTICE 'PASS: legacy broad public booking policies remain absent';
END
$suite$;
