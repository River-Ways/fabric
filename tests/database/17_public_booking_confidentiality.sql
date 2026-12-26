-- Public booking confidentiality and end-to-end RPC regression.
\set ON_ERROR_STOP on
BEGIN;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'appointments'
      AND policyname = 'appointments_public_select_by_ref'
  ) THEN
    RAISE EXCEPTION 'public appointment SELECT policy remains installed';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'clients'
      AND policyname IN ('clients_public_update', 'clients_public_insert')
  ) THEN
    RAISE EXCEPTION 'anonymous client write policy remains installed';
  END IF;

  IF has_table_privilege('anon', 'public.appointments', 'SELECT')
     OR has_table_privilege('anon', 'public.appointments', 'INSERT') THEN
    RAISE EXCEPTION 'anon retains direct appointment table access';
  END IF;
  IF has_table_privilege('anon', 'public.clients', 'SELECT')
     OR has_table_privilege('anon', 'public.clients', 'INSERT')
     OR has_table_privilege('anon', 'public.clients', 'UPDATE')
     OR has_table_privilege('anon', 'public.clients', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct client table access';
  END IF;
  IF has_table_privilege('anon', 'public.appointments', 'DELETE')
     OR has_table_privilege('anon', 'public.businesses', 'DELETE')
     OR has_table_privilege('anon', 'public.services', 'DELETE')
     OR has_table_privilege('anon', 'public.staff', 'DELETE') THEN
    RAISE EXCEPTION 'anon retains direct DELETE privilege on a booking table';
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

-- Fixtures are isolated from the other migration journey tests.
INSERT INTO public.organizations (id, name)
VALUES ('aa000000-0000-4000-8000-000000000099', 'Booking Privacy Test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, slug)
VALUES
  ('bb000000-0000-4000-8000-000000000099', 'Booking Privacy One', 'aa000000-0000-4000-8000-000000000099', 'booking-privacy-one'),
  ('bb000000-0000-4000-8000-000000000098', 'Booking Privacy Two', 'aa000000-0000-4000-8000-000000000099', 'booking-privacy-two')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.services (id, business_id, name, duration_minutes, is_active)
VALUES
  ('cc000000-0000-4000-8000-000000000099', 'bb000000-0000-4000-8000-000000000099', 'Privacy Test Service', 60, true),
  ('cc000000-0000-4000-8000-000000000098', 'bb000000-0000-4000-8000-000000000098', 'Other Tenant Service', 60, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
VALUES (
  'dd000000-0000-4000-8000-000000000098',
  'bb000000-0000-4000-8000-000000000098',
  'ee000000-0000-4000-8000-000000000098',
  'Other Tenant Staff',
  'other-tenant-booking-privacy@test.invalid',
  'staff',
  true
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.appointments (
  id, business_id, service_id, start_time, end_time, status, booking_reference
)
VALUES (
  'ff000000-0000-4000-8000-000000000099',
  'bb000000-0000-4000-8000-000000000099',
  'cc000000-0000-4000-8000-000000000099',
  '2099-01-01 10:00:00+00',
  '2099-01-01 11:00:00+00',
  'confirmed',
  'APT-PRIVACY-0001'
)
ON CONFLICT (id) DO NOTHING;

-- Exercise the public contract as anon, not as postgres. No direct table
-- privileges are available to this caller; only the three RPCs may be used.
SET ROLE anon;
DO $$
DECLARE
  v_catalog jsonb;
  v_busy boolean;
  v_free boolean;
  v_reference text;
  v_appointment_id uuid;
BEGIN
  v_catalog := public.get_public_booking_catalog('booking-privacy-one');
  IF v_catalog->'business'->>'id' <> 'bb000000-0000-4000-8000-000000000099' THEN
    RAISE EXCEPTION 'public catalog returned the wrong business';
  END IF;
  IF jsonb_array_length(v_catalog->'services') <> 1
     OR v_catalog->'services'->0->>'id' <> 'cc000000-0000-4000-8000-000000000099' THEN
    RAISE EXCEPTION 'public catalog leaked another tenant service';
  END IF;

  SELECT available INTO v_busy
  FROM public.get_public_booking_slot_availability(
    'booking-privacy-one',
    'cc000000-0000-4000-8000-000000000099',
    NULL,
    ARRAY['2099-01-01 10:00:00+00'::timestamptz]
  );
  SELECT available INTO v_free
  FROM public.get_public_booking_slot_availability(
    'booking-privacy-one',
    'cc000000-0000-4000-8000-000000000099',
    NULL,
    ARRAY['2099-01-01 11:00:00+00'::timestamptz]
  );
  IF v_busy IS DISTINCT FROM false OR v_free IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'slot availability RPC returned incorrect booleans';
  END IF;

  SELECT booking_reference, appointment_id
    INTO v_reference, v_appointment_id
  FROM public.book_appointment_by_slug(
    'booking-privacy-one',
    'cc000000-0000-4000-8000-000000000099',
    'Privacy Test Customer',
    'privacy-customer@test.invalid',
    '2099-01-01 12:00:00+00',
    NULL,
    NULL,
    NULL
  );
  IF v_reference IS NULL OR v_appointment_id IS NULL THEN
    RAISE EXCEPTION 'anonymous booking RPC did not return a booking receipt';
  END IF;

  BEGIN
    PERFORM * FROM public.book_appointment_by_slug(
      'booking-privacy-one',
      'cc000000-0000-4000-8000-000000000099',
      'Privacy Test Customer',
      'privacy-customer@test.invalid',
      '2099-01-01 12:00:00+00',
      NULL,
      NULL,
      NULL
    );
    RAISE EXCEPTION 'duplicate concurrent booking was accepted';
  EXCEPTION WHEN SQLSTATE '23505' THEN
    NULL;
  END;

  BEGIN
    PERFORM * FROM public.book_appointment_by_slug(
      'booking-privacy-one',
      'cc000000-0000-4000-8000-000000000099',
      'Privacy Test Customer',
      'privacy-customer@test.invalid',
      '2099-01-01 13:00:00+00',
      NULL,
      NULL,
      'dd000000-0000-4000-8000-000000000098'
    );
    RAISE EXCEPTION 'cross-tenant staff assignment was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;
END $$;
RESET ROLE;

-- The security-definer write path persisted the booking despite anon having no
-- direct INSERT privileges. Clean every fixture row after assertions.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.appointments
    WHERE booking_reference LIKE 'APT-%'
      AND business_id = 'bb000000-0000-4000-8000-000000000099'
      AND start_time = '2099-01-01 12:00:00+00'
  ) THEN
    RAISE EXCEPTION 'anonymous booking did not persist its appointment';
  END IF;
END $$;

DELETE FROM public.appointments WHERE business_id IN (
  'bb000000-0000-4000-8000-000000000099',
  'bb000000-0000-4000-8000-000000000098'
);
DELETE FROM public.clients WHERE business_id IN (
  'bb000000-0000-4000-8000-000000000099',
  'bb000000-0000-4000-8000-000000000098'
);
DELETE FROM public.services WHERE business_id IN (
  'bb000000-0000-4000-8000-000000000099',
  'bb000000-0000-4000-8000-000000000098'
);
DELETE FROM public.staff WHERE business_id = 'bb000000-0000-4000-8000-000000000098';
DELETE FROM public.businesses WHERE id IN (
  'bb000000-0000-4000-8000-000000000099',
  'bb000000-0000-4000-8000-000000000098'
);
DELETE FROM public.organizations WHERE id = 'aa000000-0000-4000-8000-000000000099';

SELECT 'PASS: anonymous booking access is limited to scoped RPCs' AS result;
ROLLBACK;
