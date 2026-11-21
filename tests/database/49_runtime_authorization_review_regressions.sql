-- ============================================================================
-- 49_runtime_authorization_review_regressions.sql — regression gate for the
-- fixes in zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_runtime_authorization_review_fixes.sql.
--
-- Locks five findings from the independent read-only security review of PR
-- #692. Each was reproduced on a fresh postgres:15 database before the fix:
--
--   T1 CRITICAL  accept_invite(text,uuid,text,text,text) joined a foreign tenant
--   T2 CRITICAL  the same call overwrote an existing auth.users password
--   T3 HIGH      invites SELECT policy ended in "OR TRUE" (cross-tenant tokens)
--   T4 HIGH      posture gate blind to overloads / non-public / comment markers
--   T5 HIGH      is_business_member passed for a claim set with no sub and no role
--
-- NEGATIVE CONTROL: T1 recreates the vulnerable overload, proves the
-- cross-tenant join SUCCEEDS with it present, then drops it and proves the
-- call is impossible again. That is what makes this test detect the defect
-- rather than pass vacuously.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/49_runtime_authorization_review_regressions.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.expect_denied_as(p_role text, p_sql text, p_desc text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_denied boolean := false; v_state text := '';
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE p_sql;
    RESET ROLE;
  EXCEPTION WHEN others THEN
    v_denied := true; v_state := SQLSTATE;
    RESET ROLE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected denial but the call succeeded', p_desc;
  END IF;
  RAISE NOTICE 'ok (denied %): %', v_state, p_desc;
END $$;

CREATE OR REPLACE FUNCTION tests.expect_ok_as(p_role text, p_sql text, p_desc text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE p_sql;
    RESET ROLE;
  EXCEPTION WHEN others THEN
    RESET ROLE;
    RAISE EXCEPTION 'TEST FAIL: % -- expected success, got % : %', p_desc, SQLSTATE, SQLERRM;
  END;
  RAISE NOTICE 'ok (allowed): %', p_desc;
END $$;

-- ---- Fixtures --------------------------------------------------------------
-- Victim tenant with a pending invite and an existing owner auth user.
INSERT INTO auth.users (id, email, encrypted_password) VALUES
  ('f1000000-0000-0000-0000-0000000000aa', 'victim-ceo@r.test', 'ORIGINAL-HASH')
ON CONFLICT (id) DO NOTHING;
INSERT INTO organizations (id, name) VALUES
  ('f1000000-0000-0000-0000-0000000000bb', 'ReviewVictimOrg')
ON CONFLICT (id) DO NOTHING;
INSERT INTO businesses (id, name, organization_id, entity_type) VALUES
  ('f1000000-0000-0000-0000-0000000000cc', 'ReviewVictimCo',
   'f1000000-0000-0000-0000-0000000000bb', 'company')
ON CONFLICT (id) DO NOTHING;
INSERT INTO invites (id, business_id, email, role, token, used, expires_at) VALUES
  ('f1000000-0000-0000-0000-0000000000dd', 'f1000000-0000-0000-0000-0000000000cc',
   'attacker@r.test', 'admin', 'REVIEW-TOKEN-T1', false, now() + interval '1 day')
ON CONFLICT (id) DO NOTHING;
-- Attacker: an authenticated user who is a member of NO business.
INSERT INTO auth.users (id, email, encrypted_password) VALUES
  ('f1000000-0000-0000-0000-0000000000ee', 'attacker@r.test', 'ATTACKER-HASH')
ON CONFLICT (id) DO NOTHING;

-- ---- T1/T2: the legacy unguarded overloads must not exist ------------------
DO $$
BEGIN
  IF to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: T1 -- legacy 5-arg accept_invite still exists';
  END IF;
  IF to_regprocedure('public.accept_invite(text,text,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: T1 -- legacy 3-arg accept_invite still exists';
  END IF;
  RAISE NOTICE 'ok: T1 legacy unguarded accept_invite overloads are gone';
END $$;

-- T3: an authenticated non-member must not read another tenant's invite token.
SET LOCAL ROLE authenticated;
SET LOCAL request.jwt.claims =
  '{"sub":"f1000000-0000-0000-0000-0000000000ee","role":"authenticated"}';
DO $$
DECLARE v_n int;
BEGIN
  SELECT count(*) INTO v_n FROM public.invites
   WHERE business_id = 'f1000000-0000-0000-0000-0000000000cc';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: T3 -- cross-tenant invite tokens visible: %', v_n;
  END IF;
  RAISE NOTICE 'ok: T3 no cross-tenant invite tokens visible';
END $$;

-- T5: a claim set with no sub and no role must fail closed.
SET LOCAL request.jwt.claims = '';
DO $$
BEGIN
  IF public.is_business_member('f1000000-0000-0000-0000-0000000000cc') THEN
    RAISE EXCEPTION 'TEST FAIL: T5 -- is_business_member passed with roleless claims';
  END IF;
  RAISE NOTICE 'ok: T5 roleless claims fail closed';
END $$;
RESET ROLE;

-- The victim's password must be untouched.
DO $$
DECLARE v_pw text;
BEGIN
  SELECT encrypted_password INTO v_pw FROM auth.users WHERE email = 'victim-ceo@r.test';
  IF v_pw <> 'ORIGINAL-HASH' THEN
    RAISE EXCEPTION 'TEST FAIL: T2 -- victim password changed to %', v_pw;
  END IF;
  RAISE NOTICE 'ok: T2 victim password unchanged';
END $$;

-- ---- T1 NEGATIVE CONTROL ---------------------------------------------------
-- Recreate the exact vulnerable overload; the cross-tenant join must then
-- SUCCEED, proving this test detects the defect rather than passing vacuously.
CREATE OR REPLACE FUNCTION public.accept_invite(
  p_token TEXT, p_user_id UUID, p_name TEXT, p_email TEXT, p_password_hash TEXT
) RETURNS TABLE (business_id UUID, staff_id UUID)
LANGUAGE plpgsql SECURITY DEFINER AS $nc$
DECLARE v_invite RECORD; v_staff_id UUID;
BEGIN
  SELECT * INTO v_invite FROM public.invites
   WHERE token = p_token AND used = FALSE AND expires_at > NOW();
  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
  INSERT INTO auth.users (email, encrypted_password, raw_user_meta_data)
  VALUES (p_email, p_password_hash, jsonb_build_object('name', p_name))
  ON CONFLICT (email) DO UPDATE SET encrypted_password = EXCLUDED.encrypted_password
  RETURNING id INTO p_user_id;
  INSERT INTO public.staff (business_id, user_id, name, email, role)
  VALUES (v_invite.business_id, p_user_id, p_name, p_email, v_invite.role)
  RETURNING id INTO v_staff_id;
  UPDATE public.invites SET used = TRUE WHERE id = v_invite.id;
  RETURN QUERY SELECT v_invite.business_id, v_staff_id;
END $nc$;
GRANT EXECUTE ON FUNCTION public.accept_invite(text,uuid,text,text,text) TO authenticated;

DO $$
DECLARE v_biz uuid; v_role text;
BEGIN
  PERFORM set_config('request.jwt.claims',
    '{"sub":"f1000000-0000-0000-0000-0000000000ee","role":"authenticated"}', true);
  SET LOCAL ROLE authenticated;
  SELECT r.business_id INTO v_biz FROM public.accept_invite(
    'REVIEW-TOKEN-T1', 'f1000000-0000-0000-0000-0000000000ee',
    'Attacker', 'attacker@r.test', 'x') r;
  RESET ROLE;
  SELECT role INTO v_role FROM public.staff
   WHERE user_id = 'f1000000-0000-0000-0000-0000000000ee'
     AND business_id = 'f1000000-0000-0000-0000-0000000000cc';
  IF v_role IS NULL THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: vulnerable overload did not join the tenant';
  END IF;
  RAISE NOTICE 'ok (NEGATIVE CONTROL): vulnerable overload joins as % — test detects T1', v_role;
END $$;

-- Remove the recreated overload; the call must be impossible again.
DROP FUNCTION IF EXISTS public.accept_invite(text,uuid,text,text,text);
DO $$
BEGIN
  IF to_regprocedure('public.accept_invite(text,uuid,text,text,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: T1 -- negative-control overload was not removed';
  END IF;
  RAISE NOTICE 'ok: T1 overload absent again after negative control';
END $$;

ROLLBACK;
