-- A user's own staff row is profile-editable, but its tenant and auth
-- identity must never be transferable through the self-update RLS policy.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES
  ('c2770000-0000-4000-8000-000000000001', 'staff-owner@identity-test.invalid'),
  ('c2770000-0000-4000-8000-000000000002', 'other-user@identity-test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('a2770000-0000-4000-8000-000000000001', 'Staff Identity Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES
  ('b2770000-0000-4000-8000-000000000001', 'Staff Identity Test A', 'a2770000-0000-4000-8000-000000000001'),
  ('b2770000-0000-4000-8000-000000000002', 'Staff Identity Test B', 'a2770000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, active, is_active)
VALUES (
  'd2770000-0000-4000-8000-000000000001',
  'b2770000-0000-4000-8000-000000000001',
  'c2770000-0000-4000-8000-000000000001',
  'Identity Test Owner',
  'Identity Test Owner',
  'staff-owner@identity-test.invalid',
  'owner',
  true,
  true
)
ON CONFLICT (id) DO NOTHING;

-- A normal member in the same business, used to prove that offboarding cannot
-- be reversed by updating their own row directly.
INSERT INTO public.staff (id, business_id, user_id, name, email, role, active, is_active)
VALUES (
  'd2770000-0000-4000-8000-000000000002',
  'b2770000-0000-4000-8000-000000000001',
  'c2770000-0000-4000-8000-000000000002',
  'Identity Test Member',
  'identity-member@identity-test.invalid',
  'staff',
  true,
  true
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2770000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $test$
DECLARE
  v_visible integer;
  v_business_id uuid;
  v_user_id uuid;
  v_name text;
  v_updated integer;
  v_rejected boolean;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.staff
  WHERE id = 'd2770000-0000-4000-8000-000000000001'
    AND user_id = auth.uid();

  IF v_visible <> 1 THEN
    RAISE EXCEPTION 'Test precondition failed: authenticated owner cannot see their own staff row';
  END IF;

  -- Prove this is the self-update path, not a row hidden by RLS.
  UPDATE public.staff
  SET full_name = 'Identity Test Owner Updated'
  WHERE id = 'd2770000-0000-4000-8000-000000000001';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Test precondition failed: owner profile self-update was not allowed';
  END IF;

  -- Production currently grants these two column updates. Keep the test
  -- explicit so a future grant-level hardening can intentionally revise it.
  IF NOT has_column_privilege('authenticated', 'public.staff', 'business_id', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.staff', 'user_id', 'UPDATE') THEN
    RAISE EXCEPTION 'Test precondition changed: staff identity columns are no longer directly updateable by grants';
  END IF;

  v_rejected := false;
  BEGIN
    UPDATE public.staff
    SET business_id = 'b2770000-0000-4000-8000-000000000002'
    WHERE id = 'd2770000-0000-4000-8000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Authenticated self-update changed or was allowed to change staff.business_id';
  END IF;

  v_rejected := false;
  BEGIN
    UPDATE public.staff
    SET user_id = 'c2770000-0000-4000-8000-000000000002'
    WHERE id = 'd2770000-0000-4000-8000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Authenticated self-update changed or was allowed to change staff.user_id';
  END IF;

  -- Ordinary self-service profile edits must remain available.
  UPDATE public.staff
  SET name = 'Identity Test Owner Updated'
  WHERE id = 'd2770000-0000-4000-8000-000000000001';

  SELECT business_id, user_id, full_name INTO v_business_id, v_user_id, v_name
  FROM public.staff
  WHERE id = 'd2770000-0000-4000-8000-000000000001';

  IF v_business_id <> 'b2770000-0000-4000-8000-000000000001'
     OR v_user_id <> 'c2770000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Tenant or auth identity changed through self-update';
  END IF;

  IF v_name <> 'Identity Test Owner Updated' THEN
    RAISE EXCEPTION 'Ordinary profile update was unexpectedly blocked';
  END IF;

  -- The active owner uses the canonical lifecycle RPC to deactivate another
  -- member. The now-inactive member must not be able to reactivate themselves
  -- through staff_self_update, even though the row remains self-visible.
  PERFORM public.deactivate_staff(
    'd2770000-0000-4000-8000-000000000002',
    'self-reactivation security regression test'
  );

  PERFORM set_config(
    'request.jwt.claims',
    '{"sub":"c2770000-0000-4000-8000-000000000002","role":"authenticated"}',
    true
  );

  v_rejected := false;
  BEGIN
    UPDATE public.staff
       SET active = true, is_active = true
     WHERE id = 'd2770000-0000-4000-8000-000000000002';
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Deactivated member was able to reactivate their own staff row';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff
     WHERE id = 'd2770000-0000-4000-8000-000000000002'
       AND COALESCE(is_active, active, true) = true
  ) THEN
    RAISE EXCEPTION 'Rejected self-reactivation changed the member access state';
  END IF;
END;
$test$;

RESET ROLE;
ROLLBACK;
