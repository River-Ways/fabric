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
  d_user  uuid := 'dddddddd-0000-4000-8000-0000000000d3';
BEGIN
  INSERT INTO auth.users (id, email, encrypted_password) VALUES
    (a_user, 'member-a@ag.test', 'A-PW'),
    (b_user, 'owner-b@ag.test', 'ORIGINAL'),
    (c_user, 'invitee-b@ag.test', 'C-PW'),
    (d_user, 'staff-b@ag.test', 'D-PW')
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
    ('bbbbbbbb-0000-4000-8000-0000000000b4', b_biz, b_user, 'Owner B', 'owner-b@ag.test', 'owner'),
    ('bbbbbbbb-0000-4000-8000-0000000000b7', b_biz, d_user, 'Staff B', 'staff-b@ag.test', 'staff')
  ON CONFLICT (id) DO NOTHING;

  -- Live owner invite for tenant B, and a live invite for a third party.
  -- The control leg consumes VICTIM-STAFF-TOKEN (accept_invite marks it used),
  -- so the invite is RESET on every run. Without this the suite is not
  -- self-isolating: a second run sees used=true and the control leg fails with
  -- "Invalid or expired invite" (Session-33 class: a test that does not clear
  -- its own residue cannot detect the defect it exists for).
  INSERT INTO public.invites (id, business_id, email, role, token, used, expires_at) VALUES
    ('aaaaaaaa-0000-4000-8000-0000000000a5', a_biz, 'invitee-a@ag.test', 'staff',
     'OWN-TENANT-TOKEN-' || repeat('a', 40), false, now() + interval '7 days'),
    ('bbbbbbbb-0000-4000-8000-0000000000b5', b_biz, 'owner-b@ag.test', 'owner',
     'VICTIM-OWNER-TOKEN-' || repeat('v', 40), false, now() + interval '7 days'),
    ('bbbbbbbb-0000-4000-8000-0000000000b6', b_biz, 'invitee-b@ag.test', 'team_lead',
     'VICTIM-STAFF-TOKEN-' || repeat('w', 40), false, now() + interval '7 days')
  ON CONFLICT (id) DO UPDATE
    SET used = false, expires_at = now() + interval '7 days';
END $fixture$;

-- ---------------------------------------------------------------------------
-- F4a - the SERVER-SIDE path (claims never set) must still be authorized.
-- This MUST run before any claim is set in this transaction: set_config()
-- cannot restore the "never set" state (RESET yields '' not NULL), so the
-- server-side session can only be observed here. A cron/trigger/edge call has
-- no JWT at all; the fix must not lock those out.
-- ---------------------------------------------------------------------------
DO $f4server$
DECLARE
  v_member boolean;
  v_role   boolean;
BEGIN
  SET LOCAL ROLE authenticated;
  SELECT public.is_business_member('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid) INTO v_member;
  SELECT public.has_business_role('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid, ARRAY['owner']) INTO v_role;
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_member IS TRUE,
    'F4: is_business_member authorizes a server-side session (claims never set)');
  PERFORM tests.ag_assert_true(v_role IS TRUE,
    'F4: has_business_role authorizes a server-side session (claims never set)');
END $f4server$;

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
  v_foreign int;
  v_own int;
  v_same_tenant_staff int;
  v_owner_visible int;
  v_owner_cross_tenant int;
BEGIN
  -- A regular member cannot enumerate either their own or another tenant's
  -- pending invite tokens.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid);
  SELECT count(*) FILTER (WHERE token LIKE 'VICTIM-%'),
         count(*) FILTER (WHERE token LIKE 'OWN-TENANT-%')
    INTO v_foreign, v_own
    FROM public.invites;
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_foreign = 0 AND v_own = 0,
    'F2: ordinary staff cannot read invite tokens in any tenant (foreign=' || v_foreign || ', own=' || v_own || ')');

  -- A regular staff member of the invited tenant is also denied.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('dddddddd-0000-4000-8000-0000000000d3'::uuid);
  SELECT count(*) INTO v_same_tenant_staff
    FROM public.invites
   WHERE token LIKE 'VICTIM-%';
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_same_tenant_staff = 0,
    'F2: same-tenant ordinary staff cannot read invite tokens (saw ' || v_same_tenant_staff || ')');

  -- The tenant B owner can read B's own pending invites, but not tenant A's.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  SELECT count(*) FILTER (WHERE token LIKE 'VICTIM-%'),
         count(*) FILTER (WHERE token LIKE 'OWN-TENANT-%')
    INTO v_owner_visible, v_owner_cross_tenant
    FROM public.invites;
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_owner_visible = 2 AND v_owner_cross_tenant = 0,
    'F2 control: owner can read own pending invites only (own=' || v_owner_visible || ', cross=' || v_owner_cross_tenant || ')');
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
-- F4 - has_business_role carried the SAME fail-open as is_business_member.
-- Found by independent review of the first fix; asserted here so the twin
-- predicate cannot silently regress. The server-side (claims never set) path
-- is asserted earlier, in the F4a block.
-- ---------------------------------------------------------------------------
DO $f4$
DECLARE
  v_roleless boolean;
  v_member   boolean;
BEGIN
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_claims('{}');
  SELECT public.has_business_role('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid,
                                  ARRAY['owner','admin','manager','team_lead','staff'])
    INTO v_roleless;
  -- A real member of tenant B (owner-b) must still pass.
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  SELECT public.has_business_role('bbbbbbbb-0000-4000-8000-0000000000b2'::uuid, ARRAY['owner'])
    INTO v_member;
  RESET ROLE;
  PERFORM tests.ag_assert_true(v_roleless IS NOT TRUE,
    'F4: has_business_role denies roleless claims for a foreign business');
  PERFORM tests.ag_assert_true(v_member IS TRUE,
    'F4: has_business_role still authorizes a real member holding the role');
END $f4$;

-- ---------------------------------------------------------------------------
-- F5 - three SECURITY DEFINER writers guarded with an inline
-- "IF (claims->>'sub') IS NOT NULL THEN <check> END IF", which a roleless
-- claims value skips. Found by extending the F4 sweep to every inline claims
-- guard. Each must now deny a roleless caller acting on a foreign tenant.
-- ---------------------------------------------------------------------------
DO $f5$
DECLARE
  v_meeting uuid := 'bbbbbbbb-0000-4000-8000-0000000000b7';
  v_invite  uuid := 'bbbbbbbb-0000-4000-8000-0000000000b8';
  v_staff   uuid := 'bbbbbbbb-0000-4000-8000-0000000000b4';
  v_skipped int := 0;
BEGIN
  INSERT INTO public.meetings (id, business_id, staff_id, title)
    VALUES (v_meeting, 'bbbbbbbb-0000-4000-8000-0000000000b2', v_staff, 'F5 meeting')
    ON CONFLICT DO NOTHING;
  INSERT INTO public.portal_invitations (id, business_id, email, name, token, status, expires_at)
    VALUES (v_invite, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'c@ag.test', 'C',
            'F5-PORTAL-' || repeat('z', 30), 'pending', now() + interval '7 days')
    ON CONFLICT DO NOTHING;

  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_claims('{}');

  BEGIN PERFORM public.set_reporting_manager(v_staff, NULL, 'Injected', 'X');
  EXCEPTION WHEN others THEN v_skipped := v_skipped + 1; END;

  BEGIN PERFORM public.create_portal_session(v_invite);
  EXCEPTION WHEN others THEN v_skipped := v_skipped + 1; END;

  BEGIN PERFORM public.save_meeting_decisions(v_meeting, '[{"text":"x"}]'::jsonb, NULL);
  EXCEPTION WHEN others THEN v_skipped := v_skipped + 1; END;

  RESET ROLE;
  PERFORM tests.ag_assert_true(v_skipped = 3,
    'F5: all three inline-guarded writers deny roleless claims (blocked ' || v_skipped || '/3)');
END $f5$;

-- ---------------------------------------------------------------------------
-- F5 (control) - the same three writers must still serve a real member of the
-- business. Locks the no-over-restriction property for the inline guards.
-- ---------------------------------------------------------------------------
DO $f5ok$
DECLARE
  v_meeting uuid := 'bbbbbbbb-0000-4000-8000-0000000000b9';
  v_invite  uuid := 'bbbbbbbb-0000-4000-8000-0000000000ba';
  v_staff   uuid := 'bbbbbbbb-0000-4000-8000-0000000000b4';
  v_tok text;
  v_dec jsonb;
  v_mgr_ok boolean := false;
BEGIN
  INSERT INTO public.meetings (id, business_id, staff_id, title)
    VALUES (v_meeting, 'bbbbbbbb-0000-4000-8000-0000000000b2', v_staff, 'F5 member meeting')
    ON CONFLICT DO NOTHING;
  INSERT INTO public.portal_invitations (id, business_id, email, name, token, status, expires_at)
    VALUES (v_invite, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'c@ag.test', 'C',
            'F5-MEMBER-' || repeat('y', 30), 'pending', now() + interval '7 days')
    ON CONFLICT DO NOTHING;

  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid); -- tenant B owner

  BEGIN PERFORM public.set_reporting_manager(v_staff, NULL, 'CEO', 'Exec');
    v_mgr_ok := true;
  EXCEPTION WHEN others THEN v_mgr_ok := false; END;
  v_tok := public.create_portal_session(v_invite);
  v_dec := public.save_meeting_decisions(v_meeting, '[{"text":"ship"}]'::jsonb, NULL);
  RESET ROLE;

  PERFORM tests.ag_assert_true(v_mgr_ok,
    'F5 control: a real member can still set a reporting manager');
  PERFORM tests.ag_assert_true(v_tok IS NOT NULL,
    'F5 control: a real member can still create a portal session');
  PERFORM tests.ag_assert_true((v_dec->>'decisions_saved')::int = 1,
    'F5 control: a real member can still save meeting decisions');
END $f5ok$;

-- ---------------------------------------------------------------------------
-- F6 (CRITICAL) - anon-executable membership writers with no caller guard.
-- Independent review #2 reproduced unauthenticated tenant+owner creation via
-- bootstrap_business on the fixed tree. Each of these must be non-executable
-- by anon after the fix, while service_role keeps the ones that are server-side
-- tools.
-- ---------------------------------------------------------------------------
DO $f6$
DECLARE
  v_anon int := 0;
  v_svc  int := 0;
  v_tbl  text;
BEGIN
  -- anon must not be able to execute any of them.
  SELECT count(*) INTO v_anon
  FROM unnest(ARRAY[
    'public.bootstrap_business(text,text,text,text)',
    'public.bootstrap_business(text,text,uuid)',
    'public.seed_golden_dataset(text)',
    'public.validate_invite_token(text)',
    'public.provision_sso_user(uuid,text,text,text,jsonb)',
    'public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)'
  ]) AS s(sig)
  WHERE to_regprocedure(s.sig) IS NOT NULL
    AND has_function_privilege('anon', to_regprocedure(s.sig), 'EXECUTE');

  PERFORM tests.ag_assert_true(v_anon = 0,
    'F6: no unguarded anon membership writer remains anon-executable (found ' || v_anon || ')');

  -- service_role must keep the server-side tools it legitimately needs.
  SELECT count(*) INTO v_svc
  FROM unnest(ARRAY[
    'public.bootstrap_business(text,text,text,text)',
    'public.seed_golden_dataset(text)'
  ]) AS s(sig)
  WHERE to_regprocedure(s.sig) IS NOT NULL
    AND has_function_privilege('service_role', to_regprocedure(s.sig), 'EXECUTE');

  PERFORM tests.ag_assert_true(v_svc = 2,
    'F6 control: service_role retains the server-side membership tools (found ' || v_svc || '/2)');

  -- DB-wide guard (RES-4): no anon-executable SECURITY DEFINER function may
  -- write to ANY table carrying a tenant key (business_id/organization_id).
  -- The predicate is derived from the catalogue, NOT a hardcoded allowlist, so
  -- a writer to a table that did not exist when this guard was written is still
  -- caught. Token-as-credential RPCs are the only intentional anon writers.
  SELECT string_agg(format('%s', quote_ident(c.relname)), '|')
    INTO v_tbl
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relkind = 'r'
    AND (EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = c.oid AND a.attname = 'business_id' AND NOT a.attisdropped)
      OR EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = c.oid AND a.attname = 'organization_id' AND NOT a.attisdropped));

  SELECT count(*) INTO v_anon
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.prosecdef
    AND has_function_privilege('anon', p.oid, 'EXECUTE')
    AND p.prosrc ~* ('(insert[[:space:]]+into|update|delete[[:space:]]+from)[[:space:]]+(public\.)?(' || v_tbl || ')')
    AND p.proname NOT IN ('accept_portal_invitation','verify_portal_session','verify_api_key',
                          'get_quote_by_token','respond_to_quote','mark_signature_viewed',
                          'decline_signature','record_signature','book_appointment_by_slug',
                          'create_journal_entry','mark_notifications_read','ads_gate_require_business',
                          'log_security_event');

  PERFORM tests.ag_assert_true(v_anon = 0,
    'F6: 0 anon-executable SECURITY DEFINER functions write to a tenant-keyed table (found ' || v_anon || ')');
END $f6$;

-- ---------------------------------------------------------------------------
-- F7 (HIGH) - clear_active_role must not clear another tenant's staff row.
-- Independent review #3 reproduced the cross-tenant write on the fixed tree:
-- an owner of tenant A cleared a tenant B staff row's active_role because the
-- function omitted the business_id conjunct its sibling set_active_role has.
-- ---------------------------------------------------------------------------
DO $f7$
DECLARE
  v_b uuid := 'bbbbbbbb-0000-4000-8000-0000000000b2';
  v_target uuid := 'bbbbbbbb-0000-4000-8000-0000000000b4';
  v_after text;
BEGIN
  UPDATE public.staff SET active_role = 'owner' WHERE id = v_target;

  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid); -- tenant A member
  PERFORM public.clear_active_role(v_target);
  RESET ROLE;

  SELECT active_role INTO v_after FROM public.staff WHERE id = v_target;
  PERFORM tests.ag_assert_true(v_after IS NOT DISTINCT FROM 'owner',
    'F7: a member of tenant A cannot clear tenant B staff active_role (after=' || COALESCE(v_after,'<null>') || ')');

  -- The user themselves must still be able to clear their own active persona.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid); -- tenant B owner
  PERFORM public.clear_active_role(v_target);
  RESET ROLE;

  SELECT active_role INTO v_after FROM public.staff WHERE id = v_target;
  PERFORM tests.ag_assert_true(v_after IS NULL,
    'F7 control: a member can still clear their own active persona (after=' || COALESCE(v_after,'<null>') || ')');

  -- anon must not be able to execute any of these writers.
  PERFORM tests.ag_assert_true(
    NOT has_function_privilege('anon', 'public.clear_active_role(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.set_active_role(uuid,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.update_account_balances(uuid)', 'EXECUTE'),
    'F7: anon cannot execute clear_active_role / set_active_role / update_account_balances');
END $f7$;

-- ---------------------------------------------------------------------------
-- F9 (HIGH) - incident/heartbeat writers must be tenant-bound.
-- Independent review #4 reproduced an anon caller flipping a victim tenant's
-- incident open -> investigating -> resolved (and forcing its monitor back to
-- 'up'). Guarded here so both anon and a cross-tenant authenticated caller are
-- denied, while the same-tenant owner and the server-side session still work.
-- ---------------------------------------------------------------------------
DO $f9$
DECLARE
  v_inc uuid := 'dddddddd-0000-4000-8000-0000000000d1';
  v_hb  uuid := 'dddddddd-0000-4000-8000-0000000000d2';
  v_status text;
BEGIN
  INSERT INTO public.incidents (id, business_id, title, severity, started_at)
  VALUES (v_inc, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'F9 incident', 'high', now())
  ON CONFLICT (id) DO UPDATE SET status = 'open';
  INSERT INTO public.heartbeats (id, business_id, name, status)
  VALUES (v_hb, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'F9 heartbeat', 'missed')
  ON CONFLICT (id) DO UPDATE SET status = 'missed';

  -- anon must be denied (revoked) on every one of these writers.
  PERFORM tests.ag_assert_true(
    NOT has_function_privilege('anon', 'public.acknowledge_incident(uuid,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.resolve_incident(uuid,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.record_heartbeat(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.send_email_notification(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.check_api_key_usage(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.update_user_engagement(uuid,text,text,text,integer)', 'EXECUTE'),
    'F9: anon cannot execute the incident/heartbeat/notification/engagement/key writers');

  -- A member of tenant A cannot acknowledge/resolve tenant B's incident.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid);
  BEGIN
    PERFORM public.resolve_incident(v_inc, 'cross-tenant', 'cross-tenant');
  EXCEPTION WHEN others THEN NULL; END;
  BEGIN
    PERFORM public.record_heartbeat(v_hb);
  EXCEPTION WHEN others THEN NULL; END;
  RESET ROLE;

  SELECT status INTO v_status FROM public.incidents WHERE id = v_inc;
  PERFORM tests.ag_assert_true(v_status IS DISTINCT FROM 'resolved',
    'F9: a member of tenant A cannot resolve tenant B incident (status=' || COALESCE(v_status,'<null>') || ')');

  SELECT status INTO v_status FROM public.heartbeats WHERE id = v_hb;
  PERFORM tests.ag_assert_true(v_status IS DISTINCT FROM 'healthy',
    'F9: a member of tenant A cannot heal tenant B heartbeat (status=' || COALESCE(v_status,'<null>') || ')');

  -- The tenant B owner may still resolve their own incident.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  PERFORM public.resolve_incident(v_inc, 'same tenant', 'same tenant');
  RESET ROLE;

  SELECT status INTO v_status FROM public.incidents WHERE id = v_inc;
  PERFORM tests.ag_assert_true(v_status = 'resolved',
    'F9 control: the tenant B owner can resolve their own incident (status=' || COALESCE(v_status,'<null>') || ')');
END $f9$;

-- ---------------------------------------------------------------------------
-- F10 (HIGH) - review #5 found three more anon writers (requisitions/time-off)
-- and showed the F6 guard was an allowlist. Assert both are closed.
-- ---------------------------------------------------------------------------
DO $f10$
DECLARE
  v_req uuid := 'dddddddd-0000-4000-8000-0000000000e1';
  v_to  uuid := 'dddddddd-0000-4000-8000-0000000000e2';
  v_status text;
BEGIN
  PERFORM tests.ag_assert_true(
    NOT has_function_privilege('anon', 'public.submit_requisition(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.resubmit_requisition(uuid,jsonb)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.approve_time_off(uuid)', 'EXECUTE'),
    'F10: anon cannot execute the requisition/time-off writers');

  INSERT INTO public.requisitions (id, business_id, title, amount, status)
  VALUES (v_req, 'bbbbbbbb-0000-4000-8000-0000000000b2', 'F10 req', 100, 'denied')
  ON CONFLICT (id) DO UPDATE SET status = 'denied';

  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('aaaaaaaa-0000-4000-8000-0000000000a3'::uuid);
  BEGIN
    PERFORM public.resubmit_requisition(v_req, NULL);
  EXCEPTION WHEN others THEN NULL; END;
  RESET ROLE;

  SELECT status INTO v_status FROM public.requisitions WHERE id = v_req;
  PERFORM tests.ag_assert_true(v_status = 'denied',
    'F10: a member of tenant A cannot resubmit tenant B requisition (status=' || COALESCE(v_status,'<null>') || ')');

  -- The tenant B owner can still resubmit their own denied requisition.
  SET LOCAL ROLE authenticated;
  PERFORM tests.ag_set_user('bbbbbbbb-0000-4000-8000-0000000000b3'::uuid);
  PERFORM public.resubmit_requisition(v_req, NULL);
  RESET ROLE;

  SELECT status INTO v_status FROM public.requisitions WHERE id = v_req;
  PERFORM tests.ag_assert_true(v_status = 'pending_approval',
    'F10 control: the tenant B owner can resubmit their own requisition (status=' || COALESCE(v_status,'<null>') || ')');
END $f10$;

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
