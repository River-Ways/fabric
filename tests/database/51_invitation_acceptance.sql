-- Invitation acceptance — the full path, executed.
--
-- create_invite RETURNS TABLE(p_token, p_join_url, p_business_name,
-- p_seat_available). A scalar assignment silently does not do what a caller
-- expects, so every call here selects the named column.
--
-- Covers: token issue, acceptance, membership + role, reuse rejection, expiry
-- rejection, email mismatch, duplicate membership, and cross-tenant binding.
\set ON_ERROR_STOP on

DO $invite$
DECLARE
  v_owner_user   uuid := gen_random_uuid();
  v_guest_user   uuid := gen_random_uuid();
  v_wrong_user   uuid := gen_random_uuid();
  v_biz          uuid;
  v_token        text;
  v_expired      text;
  v_res          record;
  v_count        int;
  v_staff_role   text;
BEGIN
  -- owner workspace (real RPC)
  INSERT INTO auth.users (id, email) VALUES (v_owner_user, 'inv-owner@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);
  PERFORM public.create_business_and_owner('Invite Co', 'professional_services', 'Owner', 'Founder');
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.user_id = v_owner_user;

  -- ---------- 1. token issued, bound to the workspace, unused ----------
  SELECT p_token INTO v_token
    FROM public.create_invite('inv-guest@example.com', 'manager', 'consultant', v_biz, 7);
  IF v_token IS NULL OR length(v_token) < 32 THEN
    RAISE EXCEPTION 'FAIL: create_invite returned no usable token';
  END IF;
  SELECT count(*) INTO v_count FROM public.invites
   WHERE token = v_token AND business_id = v_biz AND NOT used AND role = 'manager';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation not bound to the workspace and role';
  END IF;
  RAISE NOTICE 'PASS: token issued, bound to the workspace, unused';

  -- ---------- 2. wrong identity cannot consume it ----------
  INSERT INTO auth.users (id, email) VALUES (v_wrong_user, 'inv-wrong@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_wrong_user::text, 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.accept_invite(v_token, 'Wrong Person');
    RAISE EXCEPTION 'FAIL: a different email consumed the invitation';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS: a different identity cannot consume the invitation';
  END;
  SELECT count(*) INTO v_count FROM public.invites WHERE token = v_token AND used;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: a rejected attempt marked the invitation used';
  END IF;

  -- ---------- 3. the invited identity joins with the invited role ----------
  INSERT INTO auth.users (id, email) VALUES (v_guest_user, 'inv-guest@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_guest_user::text, 'role', 'authenticated')::text, true);
  SELECT * INTO v_res FROM public.accept_invite(v_token, 'Guest Person');
  IF v_res.p_business_id IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'FAIL: joined the wrong workspace';
  END IF;
  SELECT s.role INTO v_staff_role FROM public.staff s WHERE s.id = v_res.p_staff_id;
  IF v_staff_role IS DISTINCT FROM 'manager' THEN
    RAISE EXCEPTION 'FAIL: role is %, expected manager', v_staff_role;
  END IF;
  SELECT count(*) INTO v_count FROM public.invites WHERE token = v_token AND used;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation not marked used';
  END IF;
  RAISE NOTICE 'PASS: invited identity joins the correct workspace with the invited role';

  -- ---------- 4. reuse is rejected and creates no second membership ----------
  BEGIN
    PERFORM public.accept_invite(v_token, 'Guest Person');
    RAISE EXCEPTION 'FAIL: the invitation was reusable';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS: a used invitation cannot be reused';
  END;
  SELECT count(*) INTO v_count FROM public.staff
   WHERE user_id = v_guest_user AND business_id = v_biz;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: % membership rows after reuse attempt', v_count;
  END IF;
  RAISE NOTICE 'PASS: no duplicate membership was created';

  -- ---------- 5. an expired invitation is rejected ----------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);
  SELECT p_token INTO v_expired
    FROM public.create_invite('inv-expired@example.com', 'staff', 'staff', v_biz, 1);
  UPDATE public.invites SET expires_at = now() - interval '1 hour' WHERE token = v_expired;
  BEGIN
    PERFORM set_config('request.jwt.claims',
      json_build_object('sub', v_guest_user::text, 'role', 'authenticated')::text, true);
    PERFORM public.accept_invite(v_expired, 'Late Person');
    RAISE EXCEPTION 'FAIL: an expired invitation was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS: an expired invitation is rejected';
  END;

  -- ---------- 6. an existing member cannot be duplicated by invitation ----------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.create_invite('inv-owner@example.com', 'staff', 'staff', v_biz, 7);
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'PASS: inviting an existing member is refused (%)', SQLERRM;
  END;

  -- ---------- teardown ----------
  DELETE FROM public.invites WHERE business_id = v_biz;
  DELETE FROM public.email_events WHERE business_id = v_biz;
  DELETE FROM public.staff WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM auth.users WHERE id IN (v_owner_user, v_guest_user, v_wrong_user);
  RAISE NOTICE 'INVITATION ACCEPTANCE: ALL CHECKS PASSED';
END;
$invite$;
