-- Regression: invite acceptance is authenticated, and invite tokens are
-- visible only to active owners/admins/managers in the owning business.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.avz_invite_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $t$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    true
  );
$t$;

CREATE OR REPLACE FUNCTION tests.avz_invite_assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $t$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $t$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

DO $fixture$
DECLARE
  a_org uuid := 'aaaaaaaa-0000-4000-8000-0000000000a1';
  b_org uuid := 'bbbbbbbb-0000-4000-8000-0000000000b1';
  a_biz uuid := 'aaaaaaaa-0000-4000-8000-0000000000a2';
  b_biz uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
  a_user uuid := 'aaaaaaaa-0000-4000-8000-0000000000a3';
  b_user uuid := 'bbbbbbbb-0000-4000-8000-0000000000b3';
  c_user uuid := 'cccccccc-0000-4000-8000-0000000000c1';
  d_user uuid := 'dddddddd-0000-4000-8000-0000000000d3';
BEGIN
  INSERT INTO auth.users (id, email, encrypted_password) VALUES
    (a_user, 'member-a@avz.test', 'A-PW'),
    (b_user, 'owner-b@avz.test', 'ORIGINAL'),
    (c_user, 'invitee-b@avz.test', 'C-PW'),
    (d_user, 'staff-b@avz.test', 'D-PW')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name, created_at, updated_at) VALUES
    (a_org, 'Invite Tenant A', now(), now()),
    (b_org, 'Invite Tenant B', now(), now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, base_currency, organization_id, entity_type) VALUES
    (a_biz, 'Invite Tenant A', 'NGN', a_org, 'company'),
    (b_biz, 'Invite Tenant B', 'NGN', b_org, 'company')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, is_active, active) VALUES
    ('aaaaaaaa-0000-4000-8000-0000000000a4', a_biz, a_user, 'Member A', 'member-a@avz.test', 'staff', true, true),
    ('bbbbbbbb-0000-4000-8000-0000000000b4', b_biz, b_user, 'Owner B', 'owner-b@avz.test', 'owner', true, true),
    ('bbbbbbbb-0000-4000-8000-0000000000b7', b_biz, d_user, 'Staff B', 'staff-b@avz.test', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.invites (id, business_id, email, role, token, used, expires_at) VALUES
    ('aaaaaaaa-0000-4000-8000-0000000000a5', a_biz, 'invitee-a@avz.test', 'staff',
     'OWN-TENANT-TOKEN-' || repeat('a', 40), false, now() + interval '7 days'),
    ('bbbbbbbb-0000-4000-8000-0000000000b5', b_biz, 'owner-b@avz.test', 'owner',
     'VICTIM-OWNER-TOKEN-' || repeat('v', 40), false, now() + interval '7 days'),
    ('bbbbbbbb-0000-4000-8000-0000000000b6', b_biz, 'invitee-b@avz.test', 'team_lead',
     'VICTIM-STAFF-TOKEN-' || repeat('w', 40), false, now() + interval '7 days')
  ON CONFLICT (id) DO UPDATE
    SET used = false, expires_at = now() + interval '7 days';
END $fixture$;

-- F1: remove both legacy overloads and retain the authenticated canonical form.
DO $f1$
BEGIN
  PERFORM tests.avz_invite_assert_true(
    to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NULL,
    'F1: unsafe five-argument invite overload is absent'
  );
  PERFORM tests.avz_invite_assert_true(
    to_regprocedure('public.accept_invite(text,text,uuid)') IS NULL,
    'F1: legacy three-argument invite overload is absent'
  );
  PERFORM tests.avz_invite_assert_true(
    has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE') IS NOT TRUE,
    'F1: anon cannot execute canonical accept_invite'
  );
  PERFORM tests.avz_invite_assert_true(
    has_function_privilege('authenticated', 'public.accept_invite(text,text)', 'EXECUTE') IS TRUE,
    'F1 control: authenticated can execute canonical accept_invite'
  );
END $f1$;

-- F1 behavioural negative control: an anonymous caller cannot reach the old
-- password-overwriting overload, and the victim account remains unchanged.
DO $f1b$
DECLARE
  v_executed boolean := false;
  v_password text;
BEGIN
  SET LOCAL ROLE anon;
  BEGIN
    -- Use a fresh attacker ID but the victim's existing email. The legacy
    -- overload's ON CONFLICT (email) DO UPDATE path must not be able to replace
    -- the victim's password, even when the invite token is otherwise valid.
    PERFORM public.accept_invite(
      'VICTIM-OWNER-TOKEN-' || repeat('v', 40),
      'eeeeeeee-0000-4000-8000-0000000000e5'::uuid,
      'Attacker',
      'owner-b@avz.test',
      'ATTACKER-CHOSEN-PW'
    );
    v_executed := true;
  EXCEPTION WHEN others THEN
    v_executed := false;
  END;
  RESET ROLE;

  SELECT encrypted_password INTO v_password
  FROM auth.users
  WHERE id = 'bbbbbbbb-0000-4000-8000-0000000000b3'::uuid;

  PERFORM tests.avz_invite_assert_true(NOT v_executed,
    'F1: anon cannot execute the removed password-overwriting overload');
  PERFORM tests.avz_invite_assert_true(v_password = 'ORIGINAL',
    'F1: victim auth password remains unchanged');
END $f1b$;

-- Server-side control: run before any JWT claim is set. RESET after set_config
-- leaves an empty setting rather than restoring the never-set NULL state.
DO $server$
DECLARE
  v_server_member boolean;
  v_server_role boolean;
BEGIN
  SET LOCAL ROLE authenticated;
  SELECT public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid)
    INTO v_server_member;
  SELECT public.has_business_role(
    'bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
    ARRAY['owner']
  ) INTO v_server_role;
  RESET ROLE;
  PERFORM tests.avz_invite_assert_true(
    v_server_member IS TRUE,
    'F3 control: an unset claims context retains the server-side path'
  );
  PERFORM tests.avz_invite_assert_true(
    v_server_role IS TRUE,
    'F4 control: an unset claims context retains the server-side role path'
  );
END $server$;

-- F2: regular staff cannot enumerate invite tokens; managers can read only
-- pending invitations belonging to their own tenant.
DO $f2$
DECLARE
  v_foreign int;
  v_own int;
  v_same_tenant_staff int;
  v_owner_visible int;
  v_owner_cross_tenant int;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid);
  SELECT count(*) FILTER (WHERE token LIKE 'VICTIM-%'),
         count(*) FILTER (WHERE token LIKE 'OWN-TENANT-%')
    INTO v_foreign, v_own
    FROM public.invites;
  RESET ROLE;
  PERFORM tests.avz_invite_assert_true(v_foreign = 0 AND v_own = 0,
    'F2: tenant A ordinary staff cannot read own or foreign invite tokens');

  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('dddddddd-0000-4000-8000-0000000000d3'::uuid);
  SELECT count(*) INTO v_same_tenant_staff
    FROM public.invites
   WHERE token LIKE 'VICTIM-%';
  RESET ROLE;
  PERFORM tests.avz_invite_assert_true(v_same_tenant_staff = 0,
    'F2: tenant B ordinary staff cannot read tenant B invite tokens');

  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  SELECT count(*) FILTER (WHERE token LIKE 'VICTIM-%'),
         count(*) FILTER (WHERE token LIKE 'OWN-TENANT-%')
    INTO v_owner_visible, v_owner_cross_tenant
    FROM public.invites;
  RESET ROLE;
  PERFORM tests.avz_invite_assert_true(v_owner_visible = 2 AND v_owner_cross_tenant = 0,
    'F2 control: tenant B owner sees only tenant B pending invite tokens');
END $f2$;

-- Control: the legitimate invitee can still redeem their own token through
-- the canonical two-argument authenticated function.
DO $control$
DECLARE
  v_business uuid;
  v_role text;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('cccccccc-0000-4000-8000-0000000000c1'::uuid);
  SELECT p_business_id, p_role INTO v_business, v_role
    FROM public.accept_invite('VICTIM-STAFF-TOKEN-' || repeat('w', 40), 'Invitee B');
  RESET ROLE;
  PERFORM tests.avz_invite_assert_true(
    v_business = 'bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
    'Control: legitimate invitee joins the invited business'
  );
  PERFORM tests.avz_invite_assert_true(v_role = 'team_lead',
    'Control: legitimate invitee receives the invited role'
  );
END $control$;

-- F3/F4: an explicitly set roleless claim set is not a server-side session.
DO $f3f4$
DECLARE
  v_member boolean;
  v_role boolean;
  v_real_member boolean;
  v_real_role boolean;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claims', '{}', true);
  SELECT public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid)
    INTO v_member;
  SELECT public.has_business_role(
    'bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
    ARRAY['owner']
  ) INTO v_role;
  RESET ROLE;

  PERFORM tests.avz_invite_assert_true(
    v_member IS NOT TRUE,
    'F3: is_business_member denies a roleless claim set for a foreign business'
  );
  PERFORM tests.avz_invite_assert_true(
    v_role IS NOT TRUE,
    'F4: has_business_role denies a roleless claim set for a foreign business'
  );

  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  SELECT public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid)
    INTO v_real_member;
  SELECT public.has_business_role(
    'bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
    ARRAY['owner']
  ) INTO v_real_role;
  RESET ROLE;

  PERFORM tests.avz_invite_assert_true(
    v_real_member IS TRUE,
    'F3 control: a real active tenant member remains authorized'
  );
  PERFORM tests.avz_invite_assert_true(
    v_real_role IS TRUE,
    'F4 control: a real tenant owner retains the requested role'
  );

  PERFORM tests.avz_invite_assert_true(
    has_function_privilege('anon', 'public.is_business_member(uuid)', 'EXECUTE') IS NOT TRUE,
    'F3: anon cannot execute the shared membership predicate'
  );
  PERFORM tests.avz_invite_assert_true(
    has_function_privilege('anon', 'public.has_business_role(uuid,text[])', 'EXECUTE') IS NOT TRUE,
    'F4: anon cannot execute the shared role predicate'
  );


END $f3f4$;

-- F5: roleless claims cannot bypass membership in inline-guarded writers.
DO $f5$
DECLARE
  v_meeting uuid := 'bbbbbbbb-0000-4000-8000-0000000000b7';
  v_invite uuid := 'bbbbbbbb-0000-4000-8000-0000000000b8';
  v_staff uuid := 'bbbbbbbb-0000-4000-8000-0000000000b4';
  v_blocked int := 0;
BEGIN
  INSERT INTO public.meetings (id, business_id, staff_id, title)
    VALUES (v_meeting, 'bbbbbbbb-0000-4000-8000-0000000000b2', v_staff, 'F5 roleless meeting')
    ON CONFLICT DO NOTHING;
  INSERT INTO public.portal_invitations (id, business_id, email, name, token, status, expires_at)
    VALUES (v_invite, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'c@avz.test', 'C',
            'F5-PORTAL-' || repeat('z', 30), 'pending', now() + interval '7 days')
    ON CONFLICT DO NOTHING;

  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claims', '{}', true);

  BEGIN
    PERFORM public.set_reporting_manager(v_staff, NULL, 'Injected', 'X');
  EXCEPTION WHEN others THEN v_blocked := v_blocked + 1;
  END;

  BEGIN
    PERFORM public.create_portal_session(v_invite);
  EXCEPTION WHEN others THEN v_blocked := v_blocked + 1;
  END;

  BEGIN
    PERFORM public.save_meeting_decisions(v_meeting, '[{"text":"injected"}]'::jsonb, NULL);
  EXCEPTION WHEN others THEN v_blocked := v_blocked + 1;
  END;
  RESET ROLE;

  PERFORM tests.avz_invite_assert_true(
    v_blocked = 3,
    'F5: all three inline-guarded writers reject roleless claims'
  );
END $f5$;

-- F5 control: a real owner in the target business retains the intended paths.
DO $f5control$
DECLARE
  v_meeting uuid := 'bbbbbbbb-0000-4000-8000-0000000000b9';
  v_invite uuid := 'bbbbbbbb-0000-4000-8000-0000000000ba';
  v_staff uuid := 'bbbbbbbb-0000-4000-8000-0000000000b4';
  v_token text;
  v_decisions jsonb;
  v_manager_ok boolean := false;
BEGIN
  INSERT INTO public.meetings (id, business_id, staff_id, title)
    VALUES (v_meeting, 'bbbbbbbb-0000-4000-8000-0000000000b2', v_staff, 'F5 owner meeting')
    ON CONFLICT DO NOTHING;
  INSERT INTO public.portal_invitations (id, business_id, email, name, token, status, expires_at)
    VALUES (v_invite, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'c@avz.test', 'C',
            'F5-MEMBER-' || repeat('y', 30), 'pending', now() + interval '7 days')
    ON CONFLICT DO NOTHING;

  SET LOCAL ROLE authenticated;
  PERFORM tests.avz_invite_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);

  BEGIN
    PERFORM public.set_reporting_manager(v_staff, NULL, 'CEO', 'Exec');
    v_manager_ok := true;
  EXCEPTION WHEN others THEN v_manager_ok := false;
  END;
  v_token := public.create_portal_session(v_invite);
  v_decisions := public.save_meeting_decisions(v_meeting, '[{"text":"ship"}]'::jsonb, NULL);
  RESET ROLE;

  PERFORM tests.avz_invite_assert_true(
    v_manager_ok,
    'F5 control: an active owner can set a reporting manager'
  );
  PERFORM tests.avz_invite_assert_true(
    v_token IS NOT NULL,
    'F5 control: an active owner can create a portal session'
  );
  PERFORM tests.avz_invite_assert_true(
    (v_decisions->>'decisions_saved')::int = 1,
    'F5 control: an active owner can save meeting decisions'
  );
END $f5control$;

ROLLBACK;
\echo 'ALL CHECKS PASSED: 86_ads_gate_accept_invite_tenant_closure'
