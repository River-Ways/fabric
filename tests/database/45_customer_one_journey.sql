-- ============================================
-- 45 — Customer One journey (database acceptance)
-- ============================================
-- Proves the DATABASE half of the Customer One journey against a disposable
-- database with the real migration chain applied:
--
--   signup -> invite -> accept -> membership -> reuse / expired / mismatch
--   -> cross-tenant denial -> membership resolver agreement
--
-- The FRONTEND half (token survives authentication, gate recovery, error copy)
-- is proven by the integration branch tests. This suite cannot prove it, and
-- those tests cannot prove what is asserted here.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_customer_one_journey.sql
--
-- Runs inside a transaction and ROLLS BACK: no fixture survives the run.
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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_claims(uuid) TO authenticated;

-- ------------------------------------------------------------------
-- Fixture + the creation half of the journey (runs as owner of the DB)
-- ------------------------------------------------------------------
DO $journey$
DECLARE
  v_owner    uuid := 'c1000000-0000-4000-8000-000000000001';
  v_invitee  uuid := 'c1000000-0000-4000-8000-000000000002';
  v_other    uuid := 'c1000000-0000-4000-8000-000000000003';
  v_orgonly  uuid := 'c1000000-0000-4000-8000-000000000004';
  v_biz      uuid;
  v_biz2     uuid;
  v_org      uuid;
  v_token    text;
  v_token2   text;
  v_token3   text;
  v_token4   text;
  v_n        integer;
  v_role     text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    (v_owner,   'owner@example.test'),
    (v_invitee, 'invitee@example.test'),
    (v_other,   'other@example.test'),
    (v_orgonly, 'orgonly@example.test'),
    ('c1000000-0000-4000-8000-000000000005', 'nobody@example.test')
  ON CONFLICT (id) DO NOTHING;

  -- 1. First user creates the workspace (signup).
  PERFORM tests.set_claims(v_owner);
  PERFORM public.create_business_and_owner('Journey One Ltd', 'technology', 'Owner One', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_owner;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: signup produced no membership';
  END IF;
  SELECT role INTO v_role FROM public.staff WHERE user_id = v_owner AND business_id = v_biz;
  IF v_role <> 'owner' THEN
    RAISE EXCEPTION 'TEST FAIL: founder role is %, expected owner', v_role;
  END IF;
  RAISE NOTICE 'ok: signup created business % with owner membership', v_biz;

  -- 2. Invite a second user.
  SELECT p_token INTO v_token FROM public.create_invite('invitee@example.test', 'staff', 'staff', v_biz, 7);
  IF v_token IS NULL OR length(v_token) < 32 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invite returned no usable token';
  END IF;
  SELECT count(*) INTO v_n FROM public.invites WHERE token = v_token AND business_id = v_biz AND used = false;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: invite not scoped to the business (rows=%)', v_n;
  END IF;
  RAISE NOTICE 'ok: invitation created and scoped to %', v_biz;

  -- 3. Accept (the database step; token survival through sign-in is frontend).
  PERFORM tests.set_claims(v_invitee);
  PERFORM public.accept_invite(v_token, 'Invitee One');
  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_invitee AND business_id = v_biz;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: invitee has % membership rows, expected 1', v_n;
  END IF;
  SELECT role INTO v_role FROM public.staff WHERE user_id = v_invitee AND business_id = v_biz;
  IF v_role <> 'staff' THEN
    RAISE EXCEPTION 'TEST FAIL: invitee role is %, expected staff (privilege escalation)', v_role;
  END IF;
  RAISE NOTICE 'ok: invitee joined % as staff', v_biz;

  -- 4. Reuse must be rejected.
  BEGIN
    PERFORM public.accept_invite(v_token, 'Invitee One');
    RAISE EXCEPTION 'TEST FAIL: a consumed invitation was accepted again';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: reused invitation rejected (%)', SQLERRM;
  END;

  -- 4b. An unauthenticated caller cannot accept.
  PERFORM tests.set_claims(NULL);
  BEGIN
    PERFORM public.accept_invite(v_token, 'Nobody');
    RAISE EXCEPTION 'TEST FAIL: unauthenticated caller accepted an invitation';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: unauthenticated acceptance rejected (%)', SQLERRM;
  END;

  -- 4c. A short token is rejected before any lookup.
  BEGIN
    PERFORM public.accept_invite('short', 'Nobody');
    RAISE EXCEPTION 'TEST FAIL: a short token was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: short token rejected (%)', SQLERRM;
  END;

  -- 4d. An existing member cannot join the same business twice.
  PERFORM tests.set_claims(v_owner);
  SELECT p_token INTO v_token4 FROM public.create_invite('invitee@example.test', 'staff', 'staff', v_biz, 7);
  PERFORM tests.set_claims(v_invitee);
  BEGIN
    PERFORM public.accept_invite(v_token4, 'Invitee One');
    RAISE EXCEPTION 'TEST FAIL: an existing member joined the same business twice';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: duplicate membership rejected (%)', SQLERRM;
  END;

  -- 5. Expired invitation must be rejected.
  PERFORM tests.set_claims(v_owner);  -- create_invite is owner/admin/manager gated
  SELECT p_token INTO v_token2 FROM public.create_invite('other@example.test', 'staff', 'staff', v_biz, 7);
  UPDATE public.invites SET expires_at = now() - interval '1 day' WHERE token = v_token2;
  PERFORM tests.set_claims(v_other);
  BEGIN
    PERFORM public.accept_invite(v_token2, 'Other One');
    RAISE EXCEPTION 'TEST FAIL: an expired invitation was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: expired invitation rejected (%)', SQLERRM;
  END;

  -- 6. Mismatched email must be rejected.
  PERFORM tests.set_claims(v_owner);
  SELECT p_token INTO v_token3 FROM public.create_invite('other@example.test', 'staff', 'staff', v_biz, 7);
  PERFORM tests.set_claims(v_orgonly);
  BEGIN
    PERFORM public.accept_invite(v_token3, 'Wrong Person');
    RAISE EXCEPTION 'TEST FAIL: invitation accepted by the wrong email';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: mismatched email rejected (%)', SQLERRM;
  END;

  -- 7. A second, unrelated tenant for the isolation check.
  PERFORM tests.set_claims(v_other);
  PERFORM public.create_business_and_owner('Journey Two Ltd', 'retail', 'Other Owner', 'Owner');
  SELECT business_id INTO v_biz2 FROM public.staff WHERE user_id = v_other;
  IF v_biz2 IS NULL OR v_biz2 = v_biz THEN
    RAISE EXCEPTION 'TEST FAIL: second tenant was not isolated (biz2=%)', v_biz2;
  END IF;
  RAISE NOTICE 'ok: second tenant % created independently', v_biz2;

  -- 8. Organisation-level membership WITHOUT a staff row, for the resolver
  --    comparison (the subsidiary scenario that can make two resolvers disagree).
  SELECT organization_id INTO v_org FROM public.businesses WHERE id = v_biz;
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: business % has no organisation', v_biz;
  END IF;
  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES (v_org, v_orgonly, 'group_admin', true)
  ON CONFLICT DO NOTHING;
  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_orgonly;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: org-only user unexpectedly has % staff rows', v_n;
  END IF;
  RAISE NOTICE 'ok: org-only member prepared (no staff row) for resolver comparison';
END $journey$;

-- ------------------------------------------------------------------
-- RLS half: runs as the authenticated role, so policies actually apply
-- ------------------------------------------------------------------
SET ROLE authenticated;

DO $isolation$
DECLARE
  v_invitee uuid := 'c1000000-0000-4000-8000-000000000002';
  v_biz2    uuid;
  v_n       integer;
BEGIN
  SELECT business_id INTO v_biz2 FROM public.staff WHERE user_id = 'c1000000-0000-4000-8000-000000000003' LIMIT 1;
  PERFORM tests.set_claims(v_invitee);
  SELECT count(*) INTO v_n FROM public.staff WHERE business_id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant read leaked % staff rows', v_n;
  END IF;
  RAISE NOTICE 'ok: cross-tenant staff read denied (0 rows)';
END $isolation$;

-- ------------------------------------------------------------------
-- Membership resolver agreement — the open question, measured
-- ------------------------------------------------------------------
DO $resolver$
DECLARE
  scenarios text[][] := ARRAY[
    ['owner with direct staff row',  'c1000000-0000-4000-8000-000000000001'],
    ['invitee with direct staff row','c1000000-0000-4000-8000-000000000002'],
    ['org-level member, no staff row','c1000000-0000-4000-8000-000000000004'],
    ['user with no membership',      'c1000000-0000-4000-8000-000000000005']
  ];
  i       integer;
  v_user  uuid;
  v_label text;
  v_m     uuid;
  v_r     uuid;
  v_mrows integer;
  v_rrows integer;
BEGIN
  FOR i IN 1..array_length(scenarios, 1) LOOP
    v_label := scenarios[i][1];
    v_user  := scenarios[i][2]::uuid;
    PERFORM tests.set_claims(v_user);

    SELECT count(*), min(business_id::text)::uuid INTO v_mrows, v_m FROM public.get_current_membership();
    SELECT count(*), min(business_id::text)::uuid INTO v_rrows, v_r FROM public.resolve_current_user_context();

    RAISE NOTICE 'resolver | % | get_current_membership=(rows=%, biz=%) resolve_current_user_context=(rows=%, biz=%)',
      v_label, v_mrows, v_m, v_rrows, v_r;

    IF v_m IS DISTINCT FROM v_r THEN
      RAISE EXCEPTION 'TEST FAIL: resolvers disagree for "%": % vs %', v_label, v_m, v_r;
    END IF;
  END LOOP;

  RAISE NOTICE 'ok: both membership resolvers agree in all % scenarios', array_length(scenarios, 1);
END $resolver$;

RESET ROLE;

-- Cleanup evidence: nothing persists.
ROLLBACK;
\echo 'cleanup: transaction rolled back; no fixture retained'
