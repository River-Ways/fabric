-- An offboarded member cannot restore their own access through the
-- permissive staff_self_update profile policy. A different active business
-- manager can restore access through the canonical management path.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES
  ('c2440000-0000-4000-8000-000000000001', 'lifecycle-owner@identity-test.invalid'),
  ('c2440000-0000-4000-8000-000000000002', 'lifecycle-member@identity-test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('a2440000-0000-4000-8000-000000000001', 'Lifecycle Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('b2440000-0000-4000-8000-000000000001', 'Lifecycle Test Business', 'a2440000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('d2440000-0000-4000-8000-000000000001', 'b2440000-0000-4000-8000-000000000001', 'c2440000-0000-4000-8000-000000000001', 'Lifecycle Owner', 'Lifecycle Owner', 'lifecycle-owner@identity-test.invalid', 'owner', 'owner', true, true),
  ('d2440000-0000-4000-8000-000000000002', 'b2440000-0000-4000-8000-000000000001', 'c2440000-0000-4000-8000-000000000002', 'Lifecycle Member', 'Lifecycle Member', 'lifecycle-member@identity-test.invalid', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

-- Simulate a legitimate administrator offboarding the member.
UPDATE public.staff
SET active = false, is_active = false
WHERE id = 'd2440000-0000-4000-8000-000000000002';

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2440000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

DO $self_reactivation$
DECLARE
  v_rejected boolean := false;
  v_active boolean;
  v_is_active boolean;
BEGIN
  BEGIN
    UPDATE public.staff
    SET active = true, is_active = true
    WHERE id = 'd2440000-0000-4000-8000-000000000002';
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Offboarded member was able to self-reactivate';
  END IF;

  SELECT active, is_active INTO v_active, v_is_active
  FROM public.staff
  WHERE id = 'd2440000-0000-4000-8000-000000000002';

  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Self-reactivation attempt changed lifecycle flags: active=%, is_active=%', v_active, v_is_active;
  END IF;
END;
$self_reactivation$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2440000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

-- A different active owner remains able to reactivate the member.
UPDATE public.staff
SET active = true, is_active = true
WHERE id = 'd2440000-0000-4000-8000-000000000002';

RESET ROLE;

DO $manager_reactivation$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  SELECT active, is_active INTO v_active, v_is_active
  FROM public.staff
  WHERE id = 'd2440000-0000-4000-8000-000000000002';

  IF v_active IS DISTINCT FROM true OR v_is_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Active owner could not restore the member: active=%, is_active=%', v_active, v_is_active;
  END IF;

  RAISE NOTICE 'PASS: member self-reactivation is denied; active owner reactivation is allowed';
END;
$manager_reactivation$;

ROLLBACK;
