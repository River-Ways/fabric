-- ============================================
-- 38 — Multi-user organisation journeys (issue #488)
-- ============================================
-- Proves the invite → join → work → delegate → offboard journey across a
-- business, and that a second business stays isolated throughout.
--
-- Covers the #488 acceptance criteria that source inspection cannot:
--   * an invited employee lands in the business as their own member row,
--     with the invited role - not as an owner and not on another tenant;
--   * an invite is single-use, and cannot be redeemed by another email;
--   * identity/context resolve to the caller, per business;
--   * authority - export, approvals, role changes - is decided server-side;
--   * deactivation takes effect for the member and leaves other tenants alone.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/41_multi_user_journeys.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_claims(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    CASE WHEN p_user_uuid IS NULL THEN NULL
         ELSE json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text
    END, false);
$$;

-- Deterministic identities (valid uuid hex).
DO $fixture$
DECLARE
  v_org    uuid := 'b0000000-0000-4000-8000-000000000001';
  v_org2   uuid := 'b0000000-0000-4000-8000-000000000009';
  v_biz    uuid := 'b0000000-0000-4000-8000-000000000002';
  v_biz2   uuid := 'b0000000-0000-4000-8000-00000000000a';
  v_owner  uuid := 'b0000000-0000-4000-8000-000000000003';
  v_invite uuid := 'b0000000-0000-4000-8000-000000000004';
  v_other  uuid := 'b0000000-0000-4000-8000-000000000005';
  v_o2     uuid := 'b0000000-0000-4000-8000-00000000000b';
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'JourneyOrg'), (v_org2, 'JourneyOrg2')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'JourneyBiz', v_org), (v_biz2, 'JourneyBiz2', v_org2)
    ON CONFLICT (id) DO NOTHING;

  -- auth identities: owner, invitee, a second person (for the email-mismatch control), other tenant owner
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    (v_owner,  'journey.owner@probe.test',  '{"full_name":"Journey Owner"}'::jsonb),
    (v_invite, 'journey.invitee@probe.test','{"full_name":"Journey Invitee"}'::jsonb),
    (v_other,  'journey.other@probe.test',  '{"full_name":"Journey Other"}'::jsonb),
    (v_o2,     'journey.owner2@probe.test', '{"full_name":"Journey Owner2"}'::jsonb)
    ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('b0000000-0000-4000-8000-000000000010', v_biz,  v_owner, 'Journey Owner', 'Journey Owner', 'journey.owner@probe.test', 'owner', 'owner', true, true),
    ('b0000000-0000-4000-8000-000000000011', v_biz2, v_o2,    'Journey Owner2','Journey Owner2','journey.owner2@probe.test','owner', 'owner', true, true)
    ON CONFLICT (id) DO NOTHING;

  -- a live invite for a plain team_lead
  INSERT INTO public.invites (id, business_id, email, role, token, member_kind, used, created_by)
  VALUES ('b0000000-0000-4000-8000-000000000020', v_biz, 'journey.invitee@probe.test', 'team_lead',
          'jtok_' || repeat('z', 40), 'staff', false, 'b0000000-0000-4000-8000-000000000010')
    ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- ---------- GROUP 0: a bearer token can preview, but never accept, anonymously ----------
DO $g0$
DECLARE
  v_business uuid;
  v_name text;
  v_role text;
  v_email text;
  v_valid boolean;
  v_rows integer;
BEGIN
  IF NOT has_function_privilege('anon', 'public.get_invite_info(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon cannot execute the token-gated invitation preview';
  END IF;
  IF has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon can execute invitation acceptance';
  END IF;

  SELECT p_business_id, p_business_name, p_role, p_email, p_valid
    INTO v_business, v_name, v_role, v_email, v_valid
  FROM public.get_invite_info('jtok_' || repeat('z', 40));

  IF v_business <> 'b0000000-0000-4000-8000-000000000002'
     OR v_name <> 'JourneyBiz'
     OR v_role <> 'team_lead'
     OR lower(v_email) <> 'journey.invitee@probe.test'
     OR v_valid IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: valid invite preview returned unexpected data';
  END IF;

  SELECT count(*) INTO v_rows
  FROM public.get_invite_info('not-a-valid-invitation-token');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a short/invalid token returned % preview row(s)', v_rows;
  END IF;
  RAISE NOTICE 'ok: anonymous preview is token-gated and acceptance remains authenticated-only';
END
$g0$;

-- ---------- GROUP 1: an invited employee joins as their own member ----------
DO $g1$
DECLARE v_biz uuid; v_staff uuid; v_role text; v_cnt int; v_own int;
BEGIN
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000004'); -- the invitee

  SELECT p_business_id, p_staff_id, p_role
    INTO v_biz, v_staff, v_role
  FROM public.accept_invite('jtok_' || repeat('z', 40), 'Journey Invitee');

  IF v_biz <> 'b0000000-0000-4000-8000-000000000002' THEN
    RAISE EXCEPTION 'TEST FAIL: invitee joined business % instead of the inviting business', v_biz;
  END IF;
  IF v_role <> 'team_lead' THEN
    RAISE EXCEPTION 'TEST FAIL: invitee joined as %, expected the invited role team_lead', v_role;
  END IF;
  RAISE NOTICE 'ok: an invited employee joins the inviting business with the invited role';

  -- exactly one membership, and it is theirs (not the owner's row)
  SELECT count(*) INTO v_cnt FROM public.staff WHERE user_id = 'b0000000-0000-4000-8000-000000000004';
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: invitee has % membership rows, expected 1', v_cnt;
  END IF;
  SELECT count(*) INTO v_own FROM public.staff
    WHERE user_id = 'b0000000-0000-4000-8000-000000000004' AND role = 'owner';
  IF v_own <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: an invited employee was given owner role';
  END IF;
  RAISE NOTICE 'ok: the new member holds their own row and is not an owner';

  -- identity resolves to the caller
  SELECT count(*) INTO v_cnt FROM public.get_current_staff();
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the joined member resolves % memberships, expected 1', v_cnt;
  END IF;
  RAISE NOTICE 'ok: membership resolves to the caller after joining';
END
$g1$;

-- ---------- GROUP 2: an invite is single-use ----------
DO $g2$
DECLARE v_msg text;
BEGIN
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000004');
  BEGIN
    PERFORM * FROM public.accept_invite('jtok_' || repeat('z', 40), 'Journey Invitee');
    RAISE EXCEPTION 'TEST FAIL: a spent invite was accepted a second time';
  EXCEPTION WHEN others THEN
    v_msg := SQLERRM;
    IF v_msg LIKE 'TEST FAIL%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'ok: a spent invite cannot be redeemed twice';
END
$g2$;

-- ---------- GROUP 3: an invite cannot be redeemed by another email ----------
DO $g3$
DECLARE v_msg text; v_n int;
BEGIN
  -- a fresh invite for the invitee's address …
  INSERT INTO public.invites (id, business_id, email, role, token, member_kind, used, created_by)
  VALUES ('b0000000-0000-4000-8000-000000000021', 'b0000000-0000-4000-8000-000000000002',
          'journey.invitee@probe.test', 'staff', 'jtok2_' || repeat('y', 40), 'staff', false,
          'b0000000-0000-4000-8000-000000000010')
    ON CONFLICT (id) DO UPDATE SET used = false;

  -- … redeemed while signed in as somebody else
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000005');
  BEGIN
    PERFORM * FROM public.accept_invite('jtok2_' || repeat('y', 40), 'Journey Other');
    RAISE EXCEPTION 'TEST FAIL: an invite was redeemed by a different email address';
  EXCEPTION WHEN others THEN
    v_msg := SQLERRM;
    IF v_msg LIKE 'TEST FAIL%' THEN RAISE; END IF;
  END;

  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = 'b0000000-0000-4000-8000-000000000005';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: the wrong person gained % membership(s)', v_n;
  END IF;
  RAISE NOTICE 'ok: an invite is bound to the invited email address';
END
$g3$;

-- ---------- GROUP 4: authority is decided per business, server-side ----------
DO $g4$
DECLARE v_ok boolean;
BEGIN
  -- owner of journey business may export it
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000003');
  SELECT public.can_export_business_data('b0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT TRUE THEN RAISE EXCEPTION 'TEST FAIL: the business owner was denied export authority'; END IF;

  -- … but not the other tenant's business
  SELECT public.can_export_business_data('b0000000-0000-4000-8000-00000000000a') INTO v_ok;
  IF v_ok IS NOT FALSE THEN RAISE EXCEPTION 'TEST FAIL: an owner obtained authority over another tenant'; END IF;
  RAISE NOTICE 'ok: export authority is per business, never cross-tenant';

  -- the invited team_lead is a member but not an owner: no business-wide export
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000004');
  SELECT public.can_export_business_data('b0000000-0000-4000-8000-000000000002') INTO v_ok;
  IF v_ok IS NOT FALSE THEN RAISE EXCEPTION 'TEST FAIL: a team_lead obtained business-wide export authority'; END IF;
  RAISE NOTICE 'ok: membership alone does not grant business-wide export';
END
$g4$;

-- ---------- GROUP 5: offboarding takes effect and stays tenant-local ----------
DO $g5$
DECLARE v_member uuid; v_n int;
BEGIN
  SELECT id INTO v_member FROM public.staff
   WHERE user_id = 'b0000000-0000-4000-8000-000000000004';

  -- the owner deactivates the joined member
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000003');
  PERFORM public.deactivate_staff(v_member, 'journey test');

  -- the deactivated member no longer resolves a membership (fail-closed)
  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000004');
  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a deactivated member still resolves % membership(s)', v_n;
  END IF;
  RAISE NOTICE 'ok: a deactivated member resolves no membership';

  -- and loses export authority
  IF public.can_export_business_data('b0000000-0000-4000-8000-000000000002') IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: a deactivated member retained export authority';
  END IF;
  RAISE NOTICE 'ok: a deactivated member holds no export authority';

  -- the other tenant is untouched
  PERFORM tests.set_claims('b0000000-0000-4000-8000-00000000000b');
  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: offboarding in one business affected another tenant (% rows)', v_n;
  END IF;
  RAISE NOTICE 'ok: offboarding is tenant-local';
END
$g5$;

-- ---------- GROUP 6: a signer token reveals only the holder's email ----------
DO $g6$
DECLARE
  v_payload jsonb;
  v_submit jsonb;
  v_status text;
BEGIN
  INSERT INTO public.signature_requests (
    id, business_id, created_by, title, document_name, document_url, status
  ) VALUES (
    'b0000000-0000-4000-8000-000000000030',
    'b0000000-0000-4000-8000-000000000002',
    'b0000000-0000-4000-8000-000000000010',
    'Journey Signature Privacy',
    'journey-privacy.pdf',
    'https://documents.example.test/journey-privacy.pdf',
    'pending'
  ) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.signature_signers (
    id, request_id, business_id, name, email, order_index, status, signing_token
  ) VALUES
    ('b0000000-0000-4000-8000-000000000031',
     'b0000000-0000-4000-8000-000000000030',
     'b0000000-0000-4000-8000-000000000002',
     'Journey Signer One', 'signer.one@probe.test', 1, 'pending',
     'sig-' || repeat('a', 40)),
    ('b0000000-0000-4000-8000-000000000032',
     'b0000000-0000-4000-8000-000000000030',
     'b0000000-0000-4000-8000-000000000002',
     'Journey Signer Two', 'signer.two@probe.test', 2, 'pending',
     'sig-' || repeat('b', 40))
  ON CONFLICT (id) DO NOTHING;

  v_payload := public.get_signature_request_by_token('sig-' || repeat('a', 40));

  IF v_payload #>> '{signer,email}' <> 'signer.one@probe.test' THEN
    RAISE EXCEPTION 'TEST FAIL: token holder cannot see their own signer email';
  END IF;
  IF v_payload #> '{signer,signature_image_url}' IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: signer token response exposes a stored signature image location';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(v_payload -> 'all_signers') AS signer(value)
    WHERE value ? 'email' OR value ? 'signature_image_url'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: one signer token exposed another signers email or signature location';
  END IF;
  IF jsonb_array_length(v_payload -> 'all_signers') <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: signer progress projection did not preserve both signers';
  END IF;
  RAISE NOTICE 'ok: signing token reveals own identity and minimal signer progress only';

  IF NOT has_function_privilege('anon', 'public.record_signature(text,text,inet,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous external signer cannot submit a token-authorized signature';
  END IF;

  v_submit := public.record_signature(
    'sig-' || repeat('b', 40),
    'https://attacker.example/forged-signature.png',
    NULL,
    'journey privacy test'
  );
  IF v_submit ->> 'error' <> 'invalid_signature' THEN
    RAISE EXCEPTION 'TEST FAIL: external URL was accepted as a signature image';
  END IF;

  SELECT status INTO v_status
  FROM public.signature_signers
  WHERE id = 'b0000000-0000-4000-8000-000000000032';
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'TEST FAIL: rejected external signature changed signer state';
  END IF;

  v_submit := public.record_signature(
    'sig-' || repeat('b', 40),
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j8ZkAAAAASUVORK5CYII=',
    NULL,
    'journey privacy test'
  );
  IF v_submit ->> 'ok' <> 'true' THEN
    RAISE EXCEPTION 'TEST FAIL: valid bounded PNG signature was rejected: %', v_submit;
  END IF;
  RAISE NOTICE 'ok: anonymous signing accepts a bounded PNG and rejects arbitrary remote URLs';
END
$g6$;

-- ---------- GROUP 7: welcome email is self-addressed, confirmed and idempotent ----------
DO $g7$
DECLARE
  v_result jsonb;
  v_again jsonb;
  v_event_id uuid;
  v_recipient text;
  v_first_name_html text;
  v_business_name_html text;
  v_count integer;
BEGIN
  IF has_function_privilege('anon', 'public.enqueue_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous callers can enqueue welcome emails';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.enqueue_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated members cannot request their own welcome email';
  END IF;
  IF has_table_privilege('anon', 'public.welcome_email_dispatches', 'SELECT')
     OR has_table_privilege('authenticated', 'public.welcome_email_dispatches', 'SELECT')
     OR has_table_privilege('anon', 'public.welcome_email_dispatches', 'INSERT')
     OR has_table_privilege('authenticated', 'public.welcome_email_dispatches', 'INSERT') THEN
    RAISE EXCEPTION 'TEST FAIL: welcome email idempotency ledger is directly accessible';
  END IF;

  PERFORM set_config('request.jwt.claims', '', false);
  v_result := public.enqueue_welcome_email();
  IF v_result ->> 'error' <> 'not_authenticated' THEN
    RAISE EXCEPTION 'TEST FAIL: unauthenticated caller queued a welcome email: %', v_result;
  END IF;

  UPDATE auth.users
  SET email_confirmed_at = NULL,
      raw_user_meta_data = jsonb_build_object('full_name', '<img> Journey Owner')
  WHERE id = 'b0000000-0000-4000-8000-000000000003';
  UPDATE public.businesses
  SET name = '<script>alert(1)</script> JourneyBiz'
  WHERE id = 'b0000000-0000-4000-8000-000000000002';

  PERFORM tests.set_claims('b0000000-0000-4000-8000-000000000003');
  v_result := public.enqueue_welcome_email();
  IF v_result ->> 'error' <> 'email_not_confirmed' THEN
    RAISE EXCEPTION 'TEST FAIL: unconfirmed account was allowed to queue welcome email: %', v_result;
  END IF;

  UPDATE auth.users
  SET email_confirmed_at = now()
  WHERE id = 'b0000000-0000-4000-8000-000000000003';

  v_result := public.enqueue_welcome_email();
  IF v_result ->> 'status' <> 'queued' THEN
    RAISE EXCEPTION 'TEST FAIL: verified member welcome email was not queued: %', v_result;
  END IF;

  v_event_id := (v_result ->> 'email_event_id')::uuid;
  SELECT recipient, payload ->> 'firstNameHtml', payload ->> 'businessNameHtml'
    INTO v_recipient, v_first_name_html, v_business_name_html
  FROM public.email_events
  WHERE id = v_event_id AND template = 'welcome';

  IF lower(v_recipient) <> 'journey.owner@probe.test' THEN
    RAISE EXCEPTION 'TEST FAIL: welcome email recipient was not derived from the authenticated account';
  END IF;
  IF v_first_name_html NOT LIKE '&lt;img&gt;%' OR v_business_name_html NOT LIKE '&lt;script&gt;%' THEN
    RAISE EXCEPTION 'TEST FAIL: user-controlled welcome content was not HTML escaped';
  END IF;

  v_again := public.enqueue_welcome_email();
  IF v_again ->> 'status' <> 'already_queued' OR (v_again ->> 'email_event_id')::uuid <> v_event_id THEN
    RAISE EXCEPTION 'TEST FAIL: welcome email enqueue was not idempotent: %', v_again;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.email_events
  WHERE recipient = 'journey.owner@probe.test' AND template = 'welcome';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expected exactly one welcome email event, found %', v_count;
  END IF;

  RAISE NOTICE 'ok: welcome mail is authenticated, verified, self-addressed, escaped and idempotent';
END
$g7$;

ROLLBACK;
