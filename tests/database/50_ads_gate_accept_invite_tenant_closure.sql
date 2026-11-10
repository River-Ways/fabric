-- =============================================================================
-- REGRESSION - anonymous invite acceptance, invite-token disclosure, fail-open
-- membership predicate.
-- =============================================================================
-- Guards the defects fixed by
--   supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_ads_gate_anon_invite_tenant_closure.sql
--
-- All three were reproduced against THIS candidate's own migration chain on a
-- fresh postgres:15 (468/468 migrations) with real role switches:
--
--   F1 (CRITICAL) `accept_invite(text,uuid,text,text,text)` is SECURITY DEFINER
--      and anon-executable (it holds a PUBLIC grant), with no caller check. An
--      unauthenticated caller holding any pending invite token received a staff
--      row in that tenant at that invite's role (observed: owner) and consumed
--      the invite; and because the body does
--        INSERT INTO auth.users (...) ON CONFLICT (email)
--          DO UPDATE SET encrypted_password = EXCLUDED.encrypted_password
--      it also overwrote the password of ANY existing account (observed
--      ORIGINAL -> ATTACKER-CHOSEN-PW) -- p_email is never compared to the
--      invite's email.
--
--   F2 (HIGH) The `invites` SELECT policy ended in "OR TRUE", so any
--      authenticated user could read every tenant's live invite token. A member
--      of a different tenant read the victim's token.
--
--   F3 (HIGH) `is_business_member` authorized the caller whenever the JWT had
--      no "sub" and a role that was not anon/authenticated. A claims value that
--      was set but roleless ("{}") satisfied it, so every function guarded only
--      by it accepted an arbitrary business id: assert_business_access(<victim>)
--      passed while a real foreign member was denied.
--
-- This suite asserts the EFFECTIVE post-chain state (the 998 blanket grant and
-- the zz_ closures sort around every dated migration, so an isolated unit check
-- cannot see it) and proves the fix did not over-restrict: a legitimate
-- invitee redeeming their own invite through the canonical 2-arg form still
-- joins with the invited role.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/50_ads_gate_accept_invite_tenant_closure.sql
-- =============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.ag_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $t$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, true);
$t$;

CREATE OR REPLACE FUNCTION tests.ag_set_claims(p_json text)
RETURNS void LANGUAGE sql AS $t$
  SELECT set_config('request.jwt.claims', p_json, true);
$t$;

CREATE OR REPLACE FUNCTION tests.ag_assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $t$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $t$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

-- ---------------------------------------------------------------------------
-- Fixture: tenant A (attacker, with a real member) and tenant B (victim, with
-- an owner, a live owner invite, and a live invite for a third party).
-- ---------------------------------------------------------------------------
DO $fixture$
DECLARE
  a_org   uuid := 'aaaaaaaa-0000-4000-8000-0000000000a1';
  b_org   uuid := 'bbbbbbbb-0000-4000-8000-0000000000b1';
  a_biz   uuid := 'aaaaaaaa-0000-4000-8000-0000000000a2';
  b_biz   uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
  a_user  uuid := 'aaaaaaaa-0000-4000-8000-0000000000a3';
  b_user  uuid := 'bbbbbbbb-0000-4000-8000-0000000000b3';
  c_user  uuid := 'cccccccc-0000-4000-8000-0000000000c1';
BEGIN
  INSERT INTO auth.users (id, email, encrypted_password) VALUES
    (a_user, 'member-a@ag.test', 'A-PW'),
    (b_user, 'owner-b@ag.test', 'ORIGINAL'),
    (c_user, 'invitee-b@ag.test', 'C-PW')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name, created_at, updated_at) VALUES
    (a_org, 'Org A AG', now(), now()),
    (b_org, 'Org B AG', now(), now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, base_currency, organization_id, entity_type) VALUES
    (a_biz, 'Tenant A AG', 'NGN', a_org, 'company'),
    (b_biz, 'Tenant B AG', 'NGN', b_org, 'company')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role) VALUES
    ('aaaaaaaa-0000-4000-8000-0000000000a4', a_biz, a_user, 'Member A', 'member-a@ag.test', 'staff'),
    ('bbbbbbbb-0000-4000-8000-0000000000b4', b_biz, b_user, 'Owner B', 'owner-b@ag.test', 'owner')
  ON CONFLICT (id) DO NOTHING;

  -- Live owner invite for tenant B, and a live invite for a third party.
  INSERT INTO public.invites (id, business_id, email, role, token, used, expires_at) VALUES
    ('bbbbbbbb-0000-4000-8000-0000000000b5', b_biz, 'owner-b@ag.test', 'owner',
     'VICTIM-OWNER-TOKEN-' || repeat('v', 40), false, now() + interval '7 days'),
    ('bbbbbbbb-0000-4000-8000-0000000000b6', b_biz, 'invitee-b@ag.test', 'team_lead',
     'VICTIM-STAFF-TOKEN-' || repeat('w', 40), false, now() + interval '7 days')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ---------------------------------------------------------------------------
-- F1 - the anon-executable overload must be gone.
-- ---------------------------------------------------------------------------
DO $f1$
BEGIN
  PERFORM tests.ag_assert_true(
    to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NULL,
    'F1: the anon-executable accept_invite(text,uuid,text,text,text) overload is dropped');
  PERFORM tests.ag_assert_true(
    to_regprocedure('public.accept_invite(text,text,uuid)') IS NULL,
    'F1: the dead accept_invite(text,text,uuid) overload is dropped');
  PERFORM tests.ag_assert_true(
    has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE') IS NOT TRUE,
    'F1: anon cannot EXECUTE the canonical 2-arg accept_invite');
END $f1$;

-- ---------------------------------------------------------------------------
-- F1 (behavioural) - an anonymous caller cannot reach a tenant via accept_invite.
-- ---------------------------------------------------------------------------
DO $f1b$
DECLARE
  v_leaked boolean := false;
BEGIN
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.accept_invite('VICTIM-OWNER-TOKEN-' || repeat('v', 40),
                                 'bbbbbbbb-0000-4000-8000-0000000000b3'::uuid,
                                 'Attacker', 'attacker@evil.test', 'PW');
    v_leaked := true;
  EXCEPTION WHEN others THEN
    v_leaked := false;
  END;
  RESET ROLE;
  PERFORM tests.ag_assert_true(NOT v_leaked,
    'F1: anon cannot accept an invite through any accept_invite signature');
END $f1b$;

-- ---------------------------------------------------------------------------
-- F2 - a member of tenant A cannot read tenant B's live invite tokens.
-- ---------------------------------------------------------------------------
DO $f2$
DECLARE
  v_visible int;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid);
  SELECT count(*) INTO v_visible
    FROM public.invites
   WHERE token LIKE 'VICTIM-%';
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_visible = 0,
    'F2: a member of another tenant cannot read tenant B live invite tokens (saw ' || v_visible || ')');
END $f2$;

-- ---------------------------------------------------------------------------
-- F3 - a roleless claim set must not authorize an arbitrary business.
-- ---------------------------------------------------------------------------
DO $f3$
DECLARE
  v_member boolean;
  v_guard_passed boolean := false;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_claims('{}');
  SELECT public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid) INTO v_member;
  BEGIN
    PERFORM public.assert_business_access('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid);
    v_guard_passed := true;
  EXCEPTION WHEN others THEN
    v_guard_passed := false;
  END;
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_member IS NOT TRUE,
    'F3: is_business_member denies roleless claims for a foreign business');
  PERFORM tests.ag_assert_true(NOT v_guard_passed,
    'F3: assert_business_access denies roleless claims for a foreign business');
END $f3$;

-- ---------------------------------------------------------------------------
-- Control - the fix must not break the legitimate flow.
-- ---------------------------------------------------------------------------
DO $control$
DECLARE
  v_biz uuid;
  v_role text;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('cccccccc-0000-4000-8000-0000000000c1'::uuid);
  SELECT p_business_id, p_role INTO v_biz, v_role
    FROM public.accept_invite('VICTIM-STAFF-TOKEN-' || repeat('w', 40), 'Invitee B');
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_biz = 'bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
    'control: an invited user still joins the inviting business');
  PERFORM tests.ag_assert_true(v_role = 'team_lead',
    'control: the invited role is preserved (got ' || coalesce(v_role, '<null>') || ')');
END $control$;

ROLLBACK;

\echo 'ALL CHECKS PASSED: 50_ads_gate_accept_invite_tenant_closure'
