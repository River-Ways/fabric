-- =============================================================================
-- REGRESSION — anonymous public-booking surface is closed and RPC-scoped
-- =============================================================================
-- The previous direct-table flow exposed cross-tenant appointment/client data.
-- The final chain must remove anonymous table privileges and policies, while
-- the public page continues through the slug-scoped, data-minimized RPC.
--
-- Run after the full migration chain:
--   psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/45_public_booking_surface_lockdown.sql
-- =============================================================================

BEGIN;

-- Two isolated tenant fixtures prove slug scoping and prevent a regression to
-- returning a default/other tenant when a caller supplies an arbitrary slug.
INSERT INTO auth.users (id, email) VALUES
  ('c1000000-0000-0000-0000-000000000001', 'public-booking-a@tnt.test'),
  ('d1000000-0000-0000-0000-000000000002', 'public-booking-b@tnt.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('ccc10000-0000-0000-0000-000000000001', 'Public Booking Org A'),
  ('ddd10000-0000-0000-0000-000000000002', 'Public Booking Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses
  (id, name, organization_id, slug, brand_name, address, phone, industry)
VALUES
  ('c1111111-1111-1111-1111-111111111111', 'Public Booking A', 'ccc10000-0000-0000-0000-000000000001', 'public-booking-a', 'A Studio', 'Private A address', '555-0101', 'services'),
  ('d1111111-1111-1111-1111-111111111111', 'Public Booking B', 'ddd10000-0000-0000-0000-000000000002', 'public-booking-b', 'B Studio', 'Private B address', '555-0102', 'services')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff
  (id, business_id, user_id, name, email, role, member_kind, is_active, active)
VALUES
  ('c1000000-0000-0000-0000-000000000001', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'Private Staff A', 'public-booking-a@tnt.test', 'owner', 'owner', true, true),
  ('d1000000-0000-0000-0000-000000000002', 'd1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-000000000002', 'Private Staff B', 'public-booking-b@tnt.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.services
  (id, business_id, name, description, duration_minutes, price, color, is_active)
VALUES
  ('c2222222-2222-2222-2222-222222222222', 'c1111111-1111-1111-1111-111111111111', 'Consultation A', 'Public service description', 45, 125.00, '#123456', true),
  ('d2222222-2222-2222-2222-222222222222', 'd1111111-1111-1111-1111-111111111111', 'Consultation B', 'Other tenant service', 60, 250.00, '#654321', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.appointments
  (id, business_id, service_id, staff_id, start_time, end_time, status, notes, booking_reference)
VALUES
  ('c3333333-3333-3333-3333-333333333333', 'c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222222', 'c1000000-0000-0000-0000-000000000001', now() + interval '1 day', now() + interval '1 day 45 minutes', 'confirmed', 'PRIVATE CUSTOMER NOTE A', 'PRIVATE-BOOKING-A'),
  ('d3333333-3333-3333-3333-333333333333', 'd1111111-1111-1111-1111-111111111111', 'd2222222-2222-2222-2222-222222222222', 'd1000000-0000-0000-0000-000000000002', now() + interval '2 days', now() + interval '2 days 60 minutes', 'confirmed', 'PRIVATE CUSTOMER NOTE B', 'PRIVATE-BOOKING-B')
ON CONFLICT (id) DO NOTHING;

DO $$
DECLARE
  v_bad TEXT;
  v_pol TEXT;
  v_payload jsonb;
  v_exec boolean;
BEGIN
  -- 1. anon must hold NO privilege on any booking table, including verbs that
  -- bypass RLS or are not exposed by PostgREST's normal CRUD interface.
  SELECT string_agg(DISTINCT t.tablename, ', ')
    INTO v_bad
    FROM (VALUES ('clients'),('appointments'),('businesses'),('services'),('staff')) t(tablename)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND (
       has_table_privilege('anon', format('public.%I', t.tablename), 'SELECT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'INSERT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'UPDATE')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'DELETE')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'TRUNCATE')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'REFERENCES')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'TRIGGER')
     );
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: anon still holds privileges on booking tables: %', v_bad;
  END IF;

  -- 2. The broad anonymous write/read policies must be gone.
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

  -- 3. The public read RPC is callable by anon, but a missing/empty slug fails
  --    closed instead of returning an arbitrary default tenant.
  IF to_regprocedure('public.booking_page_data(text)') IS NULL THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(text) is not defined';
  END IF;
  SELECT has_function_privilege('anon','public.booking_page_data(text)','EXECUTE') INTO v_exec;
  IF NOT v_exec THEN
    RAISE EXCEPTION 'FAIL: anon cannot execute booking_page_data(text)';
  END IF;

  v_payload := public.booking_page_data(NULL);
  IF v_payload IS NULL OR jsonb_typeof(v_payload) <> 'object'
     OR NOT (v_payload ? 'business' AND v_payload ? 'services' AND v_payload ? 'appointments')
     OR v_payload -> 'business' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(NULL) must return an empty, well-shaped payload';
  END IF;

  v_payload := public.booking_page_data('');
  IF v_payload -> 'business' <> 'null'::jsonb THEN
    RAISE EXCEPTION 'FAIL: booking_page_data(empty slug) returned a tenant';
  END IF;

  -- 4. A valid slug returns only that tenant's public display/service fields
  --    and busy windows. It must not disclose staff identities, appointment
  --    status, booking references, client IDs, notes, address or phone.
  v_payload := public.booking_page_data('public-booking-a');
  IF v_payload -> 'business' ->> 'business_name' <> 'Public Booking A'
     OR v_payload -> 'business' ->> 'slug' <> 'public-booking-a' THEN
    RAISE EXCEPTION 'FAIL: booking_page_data returned the wrong business: %', v_payload -> 'business';
  END IF;
  IF (v_payload -> 'business') ? 'address'
     OR (v_payload -> 'business') ? 'phone'
     OR (v_payload -> 'business') ? 'industry'
     OR v_payload ? 'staff' THEN
    RAISE EXCEPTION 'FAIL: public business payload contains unnecessary private fields: %', v_payload;
  END IF;
  IF jsonb_array_length(v_payload -> 'services') <> 1
     OR v_payload -> 'services' -> 0 ->> 'name' <> 'Consultation A'
     OR (v_payload -> 'services' -> 0) ? 'business_id' THEN
    RAISE EXCEPTION 'FAIL: booking_page_data did not return only business A service fields: %', v_payload -> 'services';
  END IF;
  IF jsonb_array_length(v_payload -> 'appointments') <> 1
     OR (v_payload -> 'appointments' -> 0) ? 'staff_id'
     OR (v_payload -> 'appointments' -> 0) ? 'status'
     OR (v_payload -> 'appointments' -> 0) ? 'client_id'
     OR (v_payload -> 'appointments' -> 0) ? 'notes'
     OR (v_payload -> 'appointments' -> 0) ? 'booking_reference' THEN
    RAISE EXCEPTION 'FAIL: public availability contains identity/status/customer fields or another tenant window: %', v_payload -> 'appointments';
  END IF;

  v_payload := public.booking_page_data('public-booking-b');
  IF v_payload -> 'business' ->> 'business_name' <> 'Public Booking B'
     OR jsonb_array_length(v_payload -> 'services') <> 1
     OR v_payload -> 'services' -> 0 ->> 'name' <> 'Consultation B' THEN
    RAISE EXCEPTION 'FAIL: booking_page_data did not isolate business B: %', v_payload;
  END IF;

  -- 5. The write path remains an atomic RPC; no anonymous table write is needed.
  IF NOT has_function_privilege('anon','public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon lost EXECUTE on book_appointment_by_slug';
  END IF;

  -- 6. RLS remains enabled on the booking tables as defence in depth.
  IF EXISTS (
    SELECT 1 FROM (VALUES ('clients'),('appointments'),('businesses'),('services'),('staff')) t(tablename)
     WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
       AND NOT (SELECT relrowsecurity FROM pg_class WHERE oid = format('public.%I', t.tablename)::regclass)
  ) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on a booking table';
  END IF;

  RAISE NOTICE 'PASS: public booking is slug-scoped, minimized and RPC-only; anon has no table privileges or broad policies.';
END $$;

ROLLBACK;
