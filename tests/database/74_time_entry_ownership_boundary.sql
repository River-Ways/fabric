-- Time-entry RLS must preserve self-service while blocking peer and tenant
-- writes. Managers may manage records within their own business only.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('b2100000-0000-0000-0000-000000000001', 'time-owner-a@example.test'),
  ('b2100000-0000-0000-0000-000000000002', 'time-manager-a@example.test'),
  ('b2100000-0000-0000-0000-000000000003', 'time-staff-a1@example.test'),
  ('b2100000-0000-0000-0000-000000000004', 'time-staff-a2@example.test'),
  ('b2100000-0000-0000-0000-000000000005', 'time-staff-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('b2200000-0000-0000-0000-000000000001', 'Time org A'),
  ('b2200000-0000-0000-0000-000000000002', 'Time org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('b2300000-0000-0000-0000-000000000001', 'Time business A', 'b2200000-0000-0000-0000-000000000001'),
  ('b2300000-0000-0000-0000-000000000002', 'Time business B', 'b2200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('b2400000-0000-0000-0000-000000000001', 'b2300000-0000-0000-0000-000000000001', 'b2100000-0000-0000-0000-000000000001', 'time-owner-a@example.test', 'Time Owner', 'Time Owner', 'owner', 'owner', true, true),
  ('b2400000-0000-0000-0000-000000000002', 'b2300000-0000-0000-0000-000000000001', 'b2100000-0000-0000-0000-000000000002', 'time-manager-a@example.test', 'Time Manager', 'Time Manager', 'manager', 'staff', true, true),
  ('b2400000-0000-0000-0000-000000000003', 'b2300000-0000-0000-0000-000000000001', 'b2100000-0000-0000-0000-000000000003', 'time-staff-a1@example.test', 'Time Staff A1', 'Time Staff A1', 'staff', 'staff', true, true),
  ('b2400000-0000-0000-0000-000000000004', 'b2300000-0000-0000-0000-000000000001', 'b2100000-0000-0000-0000-000000000004', 'time-staff-a2@example.test', 'Time Staff A2', 'Time Staff A2', 'staff', 'staff', true, true),
  ('b2400000-0000-0000-0000-000000000005', 'b2300000-0000-0000-0000-000000000002', 'b2100000-0000-0000-0000-000000000005', 'time-staff-b@example.test', 'Time Staff B', 'Time Staff B', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.time_entries (id, business_id, staff_id, date, description, start_time, status)
VALUES
  ('b2500000-0000-0000-0000-000000000001', 'b2300000-0000-0000-0000-000000000001', 'b2400000-0000-0000-0000-000000000003', current_date, 'A1 original', now() - interval '2 hours', 'stopped'),
  ('b2500000-0000-0000-0000-000000000002', 'b2300000-0000-0000-0000-000000000001', 'b2400000-0000-0000-0000-000000000004', current_date, 'A2 original', now() - interval '1 hour', 'stopped'),
  ('b2500000-0000-0000-0000-000000000003', 'b2300000-0000-0000-0000-000000000002', 'b2400000-0000-0000-0000-000000000005', current_date, 'B original', now(), 'stopped')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"b2100000-0000-0000-0000-000000000003","role":"authenticated"}', false);

-- Own entry update and insert are allowed.
UPDATE public.time_entries SET description='A1 updated by owner'
WHERE id='b2500000-0000-0000-0000-000000000001';

INSERT INTO public.time_entries (business_id, staff_id, date, description, start_time, status)
VALUES ('b2300000-0000-0000-0000-000000000001', 'b2400000-0000-0000-0000-000000000003', current_date, 'A1 new own entry', now(), 'stopped');

-- Ordinary staff cannot update/delete another member's entry.
DO $peer_denial$
DECLARE affected integer;
BEGIN
  UPDATE public.time_entries SET description='peer changed'
  WHERE id='b2500000-0000-0000-0000-000000000002';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: staff updated peer time entry'; END IF;

  DELETE FROM public.time_entries WHERE id='b2500000-0000-0000-0000-000000000002';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: staff deleted peer time entry'; END IF;
END
$peer_denial$;

-- Own staff id cannot be paired with another business id.
DO $tenant_spoof$
BEGIN
  BEGIN
    UPDATE public.time_entries
    SET business_id='b2300000-0000-0000-0000-000000000002'
    WHERE id='b2500000-0000-0000-0000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: time-entry business reassignment denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: own time entry moved to another business';
END
$tenant_spoof$;

-- Manager can manage peer entries in their business, but not another tenant.
SELECT set_config('request.jwt.claims',
  '{"sub":"b2100000-0000-0000-0000-000000000002","role":"authenticated"}', false);

UPDATE public.time_entries SET description='A2 corrected by manager'
WHERE id='b2500000-0000-0000-0000-000000000002';

DO $manager_cross_tenant$
DECLARE affected integer;
BEGIN
  UPDATE public.time_entries SET description='foreign changed'
  WHERE id='b2500000-0000-0000-0000-000000000003';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: manager updated another business time entry'; END IF;
END
$manager_cross_tenant$;

RESET ROLE;
DO $persisted$
BEGIN
  IF (SELECT description FROM public.time_entries WHERE id='b2500000-0000-0000-0000-000000000001') <> 'A1 updated by owner' THEN
    RAISE EXCEPTION 'FAIL: own time-entry update did not persist';
  END IF;
  IF (SELECT description FROM public.time_entries WHERE id='b2500000-0000-0000-0000-000000000002') <> 'A2 corrected by manager' THEN
    RAISE EXCEPTION 'FAIL: manager time-entry update did not persist';
  END IF;
  IF (SELECT description FROM public.time_entries WHERE id='b2500000-0000-0000-0000-000000000003') <> 'B original' THEN
    RAISE EXCEPTION 'FAIL: foreign time entry changed';
  END IF;
  IF (SELECT count(*) FROM public.time_entries WHERE description='A1 new own entry') <> 1 THEN
    RAISE EXCEPTION 'FAIL: valid own time-entry insert did not persist';
  END IF;
  RAISE NOTICE 'PASS: time-entry self, manager and tenant boundaries';
END
$persisted$;

ROLLBACK;
