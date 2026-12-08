-- Public booking anonymous surface regression.
-- Anonymous callers may use narrow booking RPCs, never direct tenant-table
-- privileges or broad booking policies. RPC output is restricted to the slug.

BEGIN;

DO $acl$
BEGIN
  IF has_table_privilege('anon', 'public.businesses', 'SELECT')
     OR has_table_privilege('anon', 'public.services', 'SELECT')
     OR has_table_privilege('anon', 'public.staff', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'SELECT')
     OR has_table_privilege('anon', 'public.clients', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: anon still has direct privileges on public booking tables';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (tablename = 'appointments' AND policyname IN ('appointments_public_select_by_ref', 'appointments_public_insert'))
        OR (tablename = 'clients' AND policyname IN ('clients_public_insert', 'clients_public_update'))
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: legacy anonymous booking policies remain';
  END IF;

  IF NOT has_function_privilege('anon', 'public.get_public_booking_business(text)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_booking_services(text)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_booking_availability(text,timestamp with time zone,timestamp with time zone,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.book_appointment_by_slug(text,uuid,text,text,timestamp with time zone,text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: scoped public booking RPC grants are incomplete';
  END IF;
END
$acl$;

-- Seed two businesses and separate service catalogs as the database owner.
INSERT INTO public.organizations (id, name)
VALUES
  ('e1000000-0000-0000-0000-000000000001', 'Public Booking Org A'),
  ('e2000000-0000-0000-0000-000000000002', 'Public Booking Org B')
ON CONFLICT (id) DO NOTHING;

DO $disable_business_triggers$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$disable_business_triggers$;

INSERT INTO public.businesses (id, name, organization_id, slug)
VALUES
  ('e1111111-1111-1111-1111-111111111111', 'Public Booking A', 'e1000000-0000-0000-0000-000000000001', 'public-booking-a'),
  ('e2222222-2222-2222-2222-222222222222', 'Public Booking B', 'e2000000-0000-0000-0000-000000000002', 'public-booking-b')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.services (id, business_id, name, duration_minutes, price, is_active)
VALUES
  ('e1111111-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'e1111111-1111-1111-1111-111111111111', 'A Public Service', 30, 1000, true),
  ('e2222222-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'e2222222-2222-2222-2222-222222222222', 'B Private Service', 30, 2000, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.appointments (
  id, business_id, service_id, start_time, end_time, status, booking_reference
)
VALUES (
  'e1111111-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
  'e1111111-1111-1111-1111-111111111111',
  'e1111111-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  date_trunc('day', now() + interval '7 days') + interval '10 hours',
  date_trunc('day', now() + interval '7 days') + interval '10 hours 30 minutes',
  'confirmed',
  'APT-PUBLIC-A'
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE anon;

DO $public$
DECLARE
  v_business record;
  v_count integer;
  v_reference text;
BEGIN
  SELECT * INTO v_business
  FROM public.get_public_booking_business('public-booking-a');
  IF v_business.id IS DISTINCT FROM 'e1111111-1111-1111-1111-111111111111'::uuid
     OR v_business.business_name IS DISTINCT FROM 'Public Booking A' THEN
    RAISE EXCEPTION 'FAIL: business RPC did not return the requested public business';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_public_booking_services('public-booking-a');
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: service RPC leaked another business service or omitted the requested service (count=%)', v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_public_booking_services('public-booking-b');
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: second business service lookup failed (count=%)', v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_public_booking_availability(
    'public-booking-a',
    date_trunc('day', now() + interval '7 days'),
    date_trunc('day', now() + interval '8 days'),
    NULL
  );
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: availability RPC did not return only the requested business window (count=%)', v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.get_public_booking_availability(
    'public-booking-b',
    date_trunc('day', now() + interval '7 days'),
    date_trunc('day', now() + interval '8 days'),
    NULL
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: availability RPC leaked another business appointments (count=%)', v_count;
  END IF;

  SELECT booking_reference INTO v_reference
  FROM public.book_appointment_by_slug(
    'public-booking-a',
    'e1111111-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'Public Test Booker',
    'booker@public-booking.test',
    date_trunc('day', now() + interval '7 days') + interval '12 hours',
    '+2348000000000',
    'CI public booking regression',
    NULL
  );
  IF v_reference IS NULL OR v_reference NOT LIKE 'APT-%' THEN
    RAISE EXCEPTION 'FAIL: anonymous booking write RPC did not return a booking reference';
  END IF;

  RAISE NOTICE 'PASS: anonymous booking RPCs are business-scoped and direct table access is revoked';
END
$public$;

ROLLBACK;
