-- Public booking must expose only narrow RPCs, not tenant tables.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_booking_def text;
  v_availability_def text;
  v_page_def text;
  v_public_exec integer;
BEGIN
  IF has_table_privilege('anon', 'public.businesses', 'SELECT')
     OR has_table_privilege('anon', 'public.services', 'SELECT')
     OR has_table_privilege('anon', 'public.staff', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE') THEN
    RAISE EXCEPTION 'anonymous role retains direct public-booking table access';
  END IF;

  IF NOT has_function_privilege('anon', 'public.get_public_booking_page(text)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_booking_availability(text, uuid, timestamptz[])', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous public-booking RPC execution grants are incomplete';
  END IF;

  SELECT pg_get_functiondef('public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)'::regprocedure)
    INTO v_booking_def;
  SELECT pg_get_functiondef('public.get_public_booking_availability(text, uuid, timestamptz[])'::regprocedure)
    INTO v_availability_def;
  SELECT pg_get_functiondef('public.get_public_booking_page(text)'::regprocedure)
    INTO v_page_def;

  IF v_booking_def NOT ILIKE '%pg_advisory_xact_lock%'
     OR v_booking_def NOT ILIKE '%ON CONFLICT (business_id, email) DO NOTHING%'
     OR v_booking_def NOT ILIKE '%p_start_time <= now()%' THEN
    RAISE EXCEPTION 'public booking write path is missing concurrency, client-integrity or future-time guards';
  END IF;

  IF v_availability_def NOT ILIKE '%candidate.slot_start <= now()%'
     OR v_availability_def NOT ILIKE '%cardinality(p_start_times) > 64%'
     OR v_availability_def NOT ILIKE '%length(btrim(p_business_slug)) > 128%'
     OR v_page_def NOT ILIKE '%length(btrim(p_business_slug)) > 128%' THEN
    RAISE EXCEPTION 'public availability/page path is missing past-time, slug-length or bounded-request guards';
  END IF;

  SELECT count(*) INTO v_public_exec
  FROM pg_proc p
  CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
  WHERE p.oid IN (
      'public.get_public_booking_page(text)'::regprocedure,
      'public.get_public_booking_availability(text, uuid, timestamptz[])'::regprocedure,
      'public.book_appointment_by_slug(text, uuid, text, text, timestamptz, text, text, uuid)'::regprocedure
    )
    AND acl.grantee = 0
    AND acl.privilege_type = 'EXECUTE';

  IF v_public_exec > 0 THEN
    RAISE EXCEPTION 'PUBLIC still has execute on the public booking page RPC';
  END IF;
END;
$$;

SELECT 'public booking security assertions passed' AS result;
