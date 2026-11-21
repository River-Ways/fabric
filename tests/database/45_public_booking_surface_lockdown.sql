-- =============================================================================
-- REGRESSION — anonymous public-booking surface is closed and RPC-scoped
-- =============================================================================
-- Guards the defect fixed by
--   supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql
--
-- The defect was a cross-tenant confidentiality + integrity hole reachable by
-- an UNAUTHENTICATED caller, not merely a broad grant:
--   clients_public_update             {anon,authenticated} USING (business_id IS NOT NULL)
--   clients_public_insert             {public}             WITH CHECK (business_id IS NOT NULL)
--   appointments_public_select_by_ref {public}             USING (booking_reference IS NOT NULL)
-- Every clients row satisfies `business_id IS NOT NULL`, so any anon caller
-- could UPDATE any tenant's clients; every real booking satisfies
-- `booking_reference IS NOT NULL`, so any anon caller could read every
-- appointment in the system. anon also held table SELECT on appointments and
-- services and arwd on businesses.
--
-- This suite asserts the EFFECTIVE state after the whole chain (the 998 blanket
-- grant sorts after every dated migration, so an isolated unit check cannot see
-- it) and proves the public flow still has a working, least-privilege path.
--
-- Run with a privileged test role, after the full migration chain:
--   psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/45_public_booking_surface_lockdown.sql
-- =============================================================================

DO $$
DECLARE
  v_bad   TEXT;
  v_pol   TEXT;
  v_payload jsonb;
  v_exec  boolean;
BEGIN
  -- 1. anon must hold NO privilege on any booking table.
  SELECT string_agg(DISTINCT t.tablename, ', ')
    INTO v_bad
    FROM (VALUES ('clients'),('appointments'),('businesses'),('services'),('staff')) t(tablename)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND (has_table_privilege('anon', format('public.%I', t.tablename), 'SELECT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'INSERT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'UPDATE')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'DELETE'));
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: anon still holds privileges on booking tables: %', v_bad;
  END IF;

  -- 2. The anonymous policies must be gone.
  SELECT string_agg(policyname, ', ')
    INTO v_pol
    FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename IN ('clients','appointments')
     AND policyname IN ('clients_public_update','clients_public_insert',
                        'appointments_public_select_by_ref','appointments_public_insert');
  IF v_pol IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: anonymous booking policies still present: %', v_pol;
  END IF;

  -- 3. The public read path must still work, but must FAIL CLOSED without a
  --    slug: a missing/empty slug must not return an arbitrary default tenant
  --    (that would let a caller enumerate tenants by omitting the slug).
  IF to_regprocedure('public.booking_page_data(text)') IS NULL THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(text) is not defined';
  END IF;
  SELECT has_function_privilege('anon','public.booking_page_data(text)','EXECUTE') INTO v_exec;
  IF NOT v_exec THEN
    RAISE EXCEPTION 'FAIL: anon cannot execute booking_page_data(text) — public booking read path is broken';
  END IF;

  v_payload := public.booking_page_data(NULL);
  IF v_payload IS NULL OR jsonb_typeof(v_payload) <> 'object' THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(NULL) did not return a JSON object';
  END IF;
  IF NOT (v_payload ? 'business' AND v_payload ? 'services' AND v_payload ? 'staff' AND v_payload ? 'appointments') THEN
    RAISE EXCEPTION 'FAIL: booking_page_data payload is missing a required key: %', v_payload;
  END IF;
  IF v_payload -> 'business' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(NULL) returned a tenant — a missing slug must fail closed, not default to a business: %', v_payload -> 'business';
  END IF;

  v_payload := public.booking_page_data('');
  IF v_payload -> 'business' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'FAIL: booking_page_data('''') returned a tenant — an empty slug must fail closed: %', v_payload -> 'business';
  END IF;

  -- 4. The write path RPC must remain callable by anon (the booking still works).
  IF NOT has_function_privilege('anon','public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon lost EXECUTE on book_appointment_by_slug — public booking write path is broken';
  END IF;

  -- 5. RLS must stay enabled on the booking tables (defence in depth).
  IF EXISTS (
    SELECT 1 FROM (VALUES ('clients'),('appointments')) t(tablename)
     WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
       AND NOT (SELECT relrowsecurity FROM pg_class WHERE oid = format('public.%I', t.tablename)::regclass)
  ) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on a booking table';
  END IF;

  RAISE NOTICE 'PASS: public booking surface is RPC-scoped (anon has no table privileges, no anon policies, both RPCs callable, RLS on)';
END $$;
