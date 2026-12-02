-- G1 security review: comment mention notifications must not cross tenants.
-- Run after 20261008200000_shadowed_schema_column_repair.sql.
-- Client assertions run as role authenticated so RLS is part of the path;
-- notification counts run as the owner because another user's rows are not
-- client-readable by design.

BEGIN;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES ('f9000000-0000-7000-8000-000000000001', 'Mention Isolation Org') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('f9000000-0000-7000-8000-000000000002', 'Mention A', 'f9000000-0000-7000-8000-000000000001'),
    ('f9000000-0000-7000-8000-000000000003', 'Mention B', 'f9000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES
    ('f9000000-0000-7000-8000-000000000004', 'mention-actor@probe.test'),
    ('f9000000-0000-7000-8000-000000000005', 'mention-colleague@probe.test'),
    ('f9000000-0000-7000-8000-000000000006', 'mention-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('f9000000-0000-7000-8000-000000000007','f9000000-0000-7000-8000-000000000002','f9000000-0000-7000-8000-000000000004','Actor','Mention Actor','mention-actor@probe.test','owner','owner',true,true),
    ('f9000000-0000-7000-8000-000000000008','f9000000-0000-7000-8000-000000000002','f9000000-0000-7000-8000-000000000005','Colleague','Mention Colleague','mention-colleague@probe.test','staff','staff',true,true),
    ('f9000000-0000-7000-8000-000000000009','f9000000-0000-7000-8000-000000000003','f9000000-0000-7000-8000-000000000006','Foreign','Mention Foreign','mention-foreign@probe.test','owner','owner',true,true)
  ON CONFLICT (id) DO NOTHING;
  IF to_regprocedure('public.notify_comment_mentions()') IS NULL THEN
    RAISE EXCEPTION 'TEST SETUP: notify_comment_mentions() absent - apply 20261008200000 first';
  END IF;
END $fixture$;

INSERT INTO public.notification_preferences (user_id, mentions)
VALUES ('f9000000-0000-7000-8000-000000000005', TRUE)
ON CONFLICT (user_id) DO UPDATE SET mentions = TRUE;

SET LOCAL ROLE authenticated;

-- 1 + 2: forged cross-tenant mention is stripped by the sanitiser
DO $t1$
DECLARE v_mentions uuid[];
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);
  INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id, mentions) VALUES
    ('f9000000-0000-7000-8000-00000000000a','f9000000-0000-7000-8000-000000000002',
     'f9000000-0000-7000-8000-000000000004','hello','deal','f9000000-0000-7000-8000-00000000000b',
     ARRAY['f9000000-0000-7000-8000-000000000005'::uuid,'f9000000-0000-7000-8000-000000000006'::uuid]);
  SELECT mentions INTO v_mentions FROM public.comments WHERE id='f9000000-0000-7000-8000-00000000000a';
  IF NOT ('f9000000-0000-7000-8000-000000000005' = ANY(v_mentions)) THEN
    RAISE EXCEPTION 'TEST FAIL: same-business mention was stripped';
  END IF;
  IF 'f9000000-0000-7000-8000-000000000006' = ANY(v_mentions) THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant mention survived sanitisation';
  END IF;
END $t1$;

RESET ROLE;
DO $t2$
DECLARE v_colleague int; v_foreign int;
BEGIN
  SELECT count(*) INTO v_colleague FROM public.notifications
   WHERE user_id='f9000000-0000-7000-8000-000000000005' AND type='mention';
  SELECT count(*) INTO v_foreign FROM public.notifications
   WHERE user_id='f9000000-0000-7000-8000-000000000006' AND type='mention';
  IF v_colleague < 1 THEN RAISE EXCEPTION 'TEST FAIL: same-business mention produced no notification'; END IF;
  IF v_foreign <> 0 THEN RAISE EXCEPTION 'TEST FAIL: cross-tenant notification created (% rows)', v_foreign; END IF;
END $t2$;

-- 3: the preference suppresses delivery
INSERT INTO public.notification_preferences (user_id, mentions)
VALUES ('f9000000-0000-7000-8000-000000000005', FALSE)
ON CONFLICT (user_id) DO UPDATE SET mentions = FALSE;

SET LOCAL ROLE authenticated;
DO $t3$
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);
  INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id, mentions) VALUES
    ('f9000000-0000-7000-8000-00000000000c','f9000000-0000-7000-8000-000000000002',
     'f9000000-0000-7000-8000-000000000004','second','deal','f9000000-0000-7000-8000-00000000000b',
     ARRAY['f9000000-0000-7000-8000-000000000005'::uuid]);
END $t3$;

RESET ROLE;
DO $t4$
DECLARE v_count int;
BEGIN
  SELECT count(*) INTO v_count FROM public.notifications
   WHERE user_id='f9000000-0000-7000-8000-000000000005' AND type='mention'
     AND data->>'comment_id'='f9000000-0000-7000-8000-00000000000c';
  IF v_count <> 0 THEN RAISE EXCEPTION 'TEST FAIL: notification sent despite mentions = FALSE'; END IF;
END $t4$;

-- 4: RLS refuses a comment written into a foreign business
SET LOCAL ROLE authenticated;
DO $t5$
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);
  BEGIN
    INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id) VALUES
      ('f9000000-0000-7000-8000-00000000000d','f9000000-0000-7000-8000-000000000003',
       'f9000000-0000-7000-8000-000000000004','forged','deal','f9000000-0000-7000-8000-00000000000b');
    RAISE EXCEPTION 'TEST FAIL: comment inserted into a foreign business';
  EXCEPTION WHEN insufficient_privilege OR check_violation THEN NULL;
  END;
END $t5$;

-- 5: trigger functions are not directly invocable
RESET ROLE;
DO $t6$
BEGIN
  BEGIN
    PERFORM public.notify_comment_mentions();
    RAISE EXCEPTION 'TEST FAIL: notify_comment_mentions() ran outside a trigger';
  EXCEPTION WHEN others THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
  END;
END $t6$;

DO $done$ BEGIN RAISE NOTICE '55_comment_mention_isolation: ALL CHECKS PASSED'; END $done$;
ROLLBACK;
