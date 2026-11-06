-- RED TEAM REGRESSION -- send_notification recipient business resolution
--
-- MEASURED on PostgreSQL 17, full migration chain. An authenticated member
-- posting a comment that mentions a colleague:
--
--   ERROR:  Notification recipient is not a member of this business
--
-- and the COMMENT INSERT ITSELF fails. `comments` carries
-- trg_notify_comment_mentions -> notify_comment_mentions -> send_notification,
-- and send_notification inserted no business_id while
-- enforce_notification_recipient_tenant requires
-- `exists (staff where user_id = new.user_id and business_id = new.business_id)`.
-- With new.business_id NULL that predicate is never true, so it raised and the
-- whole transaction unwound. Mentioning a teammate was impossible.
--
-- This suite asserts the flow WORKS and that the boundary still holds. Both
-- halves matter: a repair that made the guard vacuous would pass the first
-- assertion and fail the last three.

DO $suite$
DECLARE
  v_org   UUID := '5a000000-0000-0000-0000-00000000000a';
  v_other UUID := '5b000000-0000-0000-0000-00000000000b';
  v_biz   UUID := '5c000000-0000-0000-0000-00000000000c';
  v_biz2  UUID := '5d000000-0000-0000-0000-00000000000d';
  v_author UUID := '5e000000-0000-0000-0000-00000000000e';
  v_recip  UUID := '5f000000-0000-0000-0000-00000000000f';
  v_ghost  UUID := '50000000-0000-0000-0000-000000000010';
  v_n      INTEGER;
  v_biz_on_row UUID;
  v_blocked BOOLEAN;
BEGIN
  INSERT INTO public.organizations(id, name) VALUES (v_org, 'OrgNR')
  ON CONFLICT DO NOTHING;
  INSERT INTO public.organizations(id, name) VALUES (v_other, 'OrgNR2')
  ON CONFLICT DO NOTHING;
  INSERT INTO public.businesses(id, name, organization_id, base_currency, entity_type)
  VALUES (v_biz, 'NRBiz', v_org, 'NGN', 'company') ON CONFLICT DO NOTHING;
  INSERT INTO public.businesses(id, name, organization_id, base_currency, entity_type)
  VALUES (v_biz2, 'NRBiz2', v_other, 'NGN', 'company') ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id, email) VALUES (v_author, 'nr-author@regression.test')
  ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id, email) VALUES (v_recip, 'nr-recip@regression.test')
  ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id, email) VALUES (v_ghost, 'nr-ghost@regression.test')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.staff(id, user_id, business_id, role, name, full_name, email, active)
  VALUES ('51000000-0000-0000-0000-000000000011', v_author, v_biz, 'owner',
          'A', 'A', 'nr-author@regression.test', TRUE) ON CONFLICT DO NOTHING;
  -- The recipient belongs to the FIRST business only.
  INSERT INTO public.staff(id, user_id, business_id, role, name, full_name, email, active)
  VALUES ('52000000-0000-0000-0000-000000000012', v_recip, v_biz, 'staff',
          'R', 'R', 'nr-recip@regression.test', TRUE) ON CONFLICT DO NOTHING;

  DELETE FROM public.notifications WHERE user_id IN (v_recip, v_ghost);

  -- ------------------------------------------- 1. mentioning a teammate works
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_author, 'role', 'authenticated')::text, TRUE);
  INSERT INTO public.comments(business_id, content, entity_type, entity_id,
                              mentions, user_id)
  VALUES (v_biz, 'please review', 'task', gen_random_uuid(),
          ARRAY[v_recip]::uuid[], v_author);
  RESET ROLE;

  SELECT count(*) INTO v_n
    FROM public.notifications
   WHERE user_id = v_recip AND type = 'mention';
  IF v_n < 1 THEN
    RAISE EXCEPTION
      'FAIL: mentioning a teammate produced no notification (comment insert may have failed)';
  END IF;

  -- --------------------------------- 2. the row carries a real business_id
  SELECT business_id INTO v_biz_on_row
    FROM public.notifications
   WHERE user_id = v_recip AND type = 'mention'
   ORDER BY created_at DESC LIMIT 1;
  IF v_biz_on_row IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION
      'FAIL: notification business_id = %, expected %', v_biz_on_row, v_biz;
  END IF;

  -- ------------- 3. a recipient with no staff row is refused, not written NULL
  v_blocked := FALSE;
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_author, 'role', 'authenticated')::text, TRUE);
  BEGIN
    PERFORM public.send_notification(v_ghost, 't', 'x', 'y', '{}'::jsonb, 'normal');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: a recipient with no staff row was accepted';
  END IF;

  SELECT count(*) INTO v_n FROM public.notifications WHERE user_id = v_ghost;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'FAIL: % notification(s) written for a non-member', v_n;
  END IF;

  -- ------ 4. a caller cannot aim a notification at a business the recipient is not in
  v_blocked := FALSE;
  BEGIN
    PERFORM public.send_notification(
      v_recip, 't', 'x', 'y',
      jsonb_build_object('business_id', v_biz2), 'normal');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION
      'FAIL: a notification was aimed at a business the recipient is not in';
  END IF;

  SELECT count(*) INTO v_n
    FROM public.notifications
   WHERE user_id = v_recip AND business_id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'FAIL: % notification(s) crossed the tenant boundary', v_n;
  END IF;

  -- --------------------------------------- 5. broadcast still reaches members
  -- broadcast_notification is a service-role-only internal: both
  -- zz_rpc_role_authorization_closure.sql and the function-privilege closure
  -- revoke it from anon/authenticated, and 04_rls_attack_suite.sql asserts an
  -- authenticated caller is DENIED. This suite is about recipient resolution
  -- (the fan-out must reach both members of the business and nothing across the
  -- tenant boundary), not about who may invoke it, so drive it as the owner --
  -- the same way the server-side caller does.
  DELETE FROM public.notifications WHERE user_id IN (v_author, v_recip);
  PERFORM public.broadcast_notification(v_biz, 'broadcast_type', 'Title', 'Body');

  SELECT count(*) INTO v_n
    FROM public.notifications
   WHERE business_id = v_biz AND type = 'broadcast_type';
  -- Both staff rows in the business must receive it.
  IF v_n <> 2 THEN
    RAISE EXCEPTION
      'FAIL: broadcast reached % of 2 members', v_n;
  END IF;

  -- ---------------------------------------------------------------- teardown
  DELETE FROM public.notifications WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.comments WHERE business_id = v_biz;
  DELETE FROM public.staff WHERE id IN
    ('51000000-0000-0000-0000-000000000011',
     '52000000-0000-0000-0000-000000000012');
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM auth.users WHERE id IN (v_author, v_recip, v_ghost);
  DELETE FROM public.organizations WHERE id IN (v_org, v_other);

  RAISE NOTICE 'NOTIFICATION RECIPIENT BUSINESS SUITE PASS';
END
$suite$;
