-- Analytics-event reads require active business membership; own-event
-- visibility remains governed by the separate "Users can view own analytics" policy.
BEGIN;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a6000000-0000-4000-8000-000000000001', 'analytics-owner-active@test.invalid'),
    ('a6000000-0000-4000-8000-000000000002', 'analytics-owner-inactive@test.invalid'),
    ('a6000000-0000-4000-8000-000000000003', 'analytics-owner-is-inactive@test.invalid'),
    ('a6000000-0000-4000-8000-000000000004', 'analytics-staff@test.invalid'),
    ('a6000000-0000-4000-8000-000000000005', 'analytics-other-business-owner@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name) VALUES
    ('a6000000-0000-4000-8000-000000000010', 'Analytics RLS Business A'),
    ('a6000000-0000-4000-8000-000000000011', 'Analytics RLS Business B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a6000000-0000-4000-8000-000000000021', 'a6000000-0000-4000-8000-000000000010', 'a6000000-0000-4000-8000-000000000001', 'Active Owner', 'analytics-owner-active@test.invalid', 'owner', 'owner', true, true),
    ('a6000000-0000-4000-8000-000000000022', 'a6000000-0000-4000-8000-000000000010', 'a6000000-0000-4000-8000-000000000002', 'Inactive Owner', 'analytics-owner-inactive@test.invalid', 'owner', 'owner', true, false),
    ('a6000000-0000-4000-8000-000000000023', 'a6000000-0000-4000-8000-000000000010', 'a6000000-0000-4000-8000-000000000003', 'Is Inactive Owner', 'analytics-owner-is-inactive@test.invalid', 'owner', 'owner', false, true),
    ('a6000000-0000-4000-8000-000000000024', 'a6000000-0000-4000-8000-000000000010', 'a6000000-0000-4000-8000-000000000004', 'Ordinary Staff', 'analytics-staff@test.invalid', 'staff', 'staff', true, true),
    ('a6000000-0000-4000-8000-000000000025', 'a6000000-0000-4000-8000-000000000011', 'a6000000-0000-4000-8000-000000000005', 'Other Owner', 'analytics-other-business-owner@test.invalid', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO UPDATE
    SET is_active = EXCLUDED.is_active, active = EXCLUDED.active, role = EXCLUDED.role;

  INSERT INTO public.analytics_events (id, business_id, event_name, user_id, category)
  VALUES
    ('a6000000-0000-4000-8000-000000000031', 'a6000000-0000-4000-8000-000000000010', 'analytics_rls_probe_a', NULL, 'security_test'),
    ('a6000000-0000-4000-8000-000000000032', 'a6000000-0000-4000-8000-000000000011', 'analytics_rls_probe_b', NULL, 'security_test'),
    ('a6000000-0000-4000-8000-000000000033', 'a6000000-0000-4000-8000-000000000010', 'analytics_inactive_owner_own_event', 'a6000000-0000-4000-8000-000000000002', 'security_test'),
    ('a6000000-0000-4000-8000-000000000034', 'a6000000-0000-4000-8000-000000000010', 'analytics_active_staff_own_event', 'a6000000-0000-4000-8000-000000000004', 'security_test'),
    ('a6000000-0000-4000-8000-000000000035', 'a6000000-0000-4000-8000-000000000010', 'analytics_inactive_is_active_own_event', 'a6000000-0000-4000-8000-000000000003', 'security_test')
  ON CONFLICT (id) DO NOTHING;
END
$fixtures$;

-- Emit the effective policy set in CI so unexpected permissive policies are
-- visible in the failure log rather than inferred from policy source alone.
SELECT policyname, qual
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'analytics_events'
ORDER BY policyname;

SET LOCAL ROLE authenticated;

SELECT set_config('request.jwt.claims', json_build_object('sub','a6000000-0000-4000-8000-000000000001','role','authenticated')::text, true);
DO $active_owner$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id = 'a6000000-0000-4000-8000-000000000031';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Active owner cannot read own business analytics'; END IF;
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id = 'a6000000-0000-4000-8000-000000000032';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Active owner can read another business analytics'; END IF;
END
$active_owner$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a6000000-0000-4000-8000-000000000002','role','authenticated')::text, true);
DO $inactive_membership_guard$
DECLARE v_memberships integer;
BEGIN
  SELECT count(*) INTO v_memberships FROM public.get_current_staff();
  IF v_memberships <> 0 THEN
    RAISE EXCEPTION 'Inactive owner unexpectedly resolves to % active memberships', v_memberships;
  END IF;
END
$inactive_membership_guard$;
DO $inactive_active_flag$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id IN (
    'a6000000-0000-4000-8000-000000000031',
    'a6000000-0000-4000-8000-000000000033',
    'a6000000-0000-4000-8000-000000000035'
  );
  IF v_count <> 0 THEN RAISE EXCEPTION 'Owner with active=false can read business or own analytics (%)', v_count; END IF;
END
$inactive_active_flag$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a6000000-0000-4000-8000-000000000003','role','authenticated')::text, true);
DO $inactive_is_active_flag$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id = 'a6000000-0000-4000-8000-000000000031';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Owner with is_active=false can read business analytics'; END IF;
END
$inactive_is_active_flag$;

SELECT set_config('request.jwt.claims', json_build_object('sub','a6000000-0000-4000-8000-000000000004','role','authenticated')::text, true);
DO $ordinary_staff$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id = 'a6000000-0000-4000-8000-000000000031';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Ordinary staff can read another user analytics'; END IF;

  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE id = 'a6000000-0000-4000-8000-000000000034';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Active staff cannot read own analytics event'; END IF;
END
$ordinary_staff$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', true);
ROLLBACK;
