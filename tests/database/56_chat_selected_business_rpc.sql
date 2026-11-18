-- Selected-business chat RPCs must never guess a staff identity.
-- Multi-business callers must name the active business; both overloads preserve
-- legacy NULL activity flags and reject cross-business recipients/channels.
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('44444444-4444-4444-4444-444444444444', 'multi-chat@tests.invalid'),
  ('55555555-5555-5555-5555-555555555551', 'recipient-a@tests.invalid'),
  ('55555555-5555-5555-5555-555555555552', 'recipient-b@tests.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('cccc0000-0000-0000-0000-000000000001', 'Chat Scope A'),
  ('dddd0000-0000-0000-0000-000000000001', 'Chat Scope B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'Chat Business A', 'cccc0000-0000-0000-0000-000000000001'),
  ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'Chat Business B', 'dddd0000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
) VALUES
  ('cc000000-0000-0000-0000-000000000001', 'cccccccc-cccc-cccc-cccc-cccccccccccc', '44444444-4444-4444-4444-444444444444', 'Multi A', 'Multi A', 'multi-chat@tests.invalid', 'staff', 'staff', NULL, NULL),
  ('dd000000-0000-0000-0000-000000000001', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '44444444-4444-4444-4444-444444444444', 'Multi B', 'Multi B', 'multi-chat@tests.invalid', 'staff', 'staff', NULL, NULL),
  ('cc000000-0000-0000-0000-000000000002', 'cccccccc-cccc-cccc-cccc-cccccccccccc', '55555555-5555-5555-5555-555555555551', 'Recipient A', 'Recipient A', 'recipient-a@tests.invalid', 'staff', 'staff', true, true),
  ('dd000000-0000-0000-0000-000000000002', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '55555555-5555-5555-5555-555555555552', 'Recipient B', 'Recipient B', 'recipient-b@tests.invalid', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.channels (id, business_id, name, description, type, created_by, is_private) VALUES
  ('c1000000-0000-0000-0000-000000000001', 'cccccccc-cccc-cccc-cccc-cccccccccccc', 'chat-scope-a', 'A public channel', 'public', 'cc000000-0000-0000-0000-000000000001', false),
  ('d1000000-0000-0000-0000-000000000001', 'dddddddd-dddd-dddd-dddd-dddddddddddd', 'chat-scope-b', 'B public channel', 'public', 'dd000000-0000-0000-0000-000000000001', false)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}',
  true
);

DO $test$
DECLARE
  v_dm_a uuid;
  v_dm_b uuid;
  v_count integer;
BEGIN
  v_dm_a := public.create_direct_channel(
    'cccccccc-cccc-cccc-cccc-cccccccccccc',
    'cc000000-0000-0000-0000-000000000002'
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.channels
    WHERE id = v_dm_a AND business_id = 'cccccccc-cccc-cccc-cccc-cccccccccccc'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: direct channel was not created in selected Business A';
  END IF;

  v_dm_b := public.create_direct_channel(
    'dddddddd-dddd-dddd-dddd-dddddddddddd',
    'dd000000-0000-0000-0000-000000000002'
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.channels
    WHERE id = v_dm_b AND business_id = 'dddddddd-dddd-dddd-dddd-dddddddddddd'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: direct channel was not created in selected Business B';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.channel_members
  WHERE channel_id = v_dm_a
    AND staff_id IN (
      'cc000000-0000-0000-0000-000000000001',
      'cc000000-0000-0000-0000-000000000002'
    );
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: Business A direct channel has incorrect members';
  END IF;

  BEGIN
    PERFORM public.create_direct_channel(
      'cccccccc-cccc-cccc-cccc-cccccccccccc',
      'dd000000-0000-0000-0000-000000000002'
    );
    RAISE EXCEPTION 'TEST FAIL: cross-business direct-message recipient was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  PERFORM public.join_channel(
    'c1000000-0000-0000-0000-000000000001',
    'cccccccc-cccc-cccc-cccc-cccccccccccc'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.channel_members
    WHERE channel_id = 'c1000000-0000-0000-0000-000000000001'
      AND staff_id = 'cc000000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: selected-business public channel join did not add the caller';
  END IF;

  BEGIN
    PERFORM public.join_channel(
      'd1000000-0000-0000-0000-000000000001',
      'cccccccc-cccc-cccc-cccc-cccccccccccc'
    );
    RAISE EXCEPTION 'TEST FAIL: cross-business public channel join was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.create_direct_channel('cc000000-0000-0000-0000-000000000002');
    RAISE EXCEPTION 'TEST FAIL: legacy direct-message RPC guessed a multi-business identity';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.join_channel('c1000000-0000-0000-0000-000000000001');
    RAISE EXCEPTION 'TEST FAIL: legacy join RPC guessed a multi-business identity';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  RAISE NOTICE 'PASS: chat RPCs require explicit selected business for multi-business users';
END
$test$;

RESET ROLE;
ROLLBACK;
