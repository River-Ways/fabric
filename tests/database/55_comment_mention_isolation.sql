-- G1 security review: comment mention notifications must not cross tenants.
--
-- Run after 20261008200000_shadowed_schema_column_repair.sql.
-- Proves, with forged ids:
--   1. a mention of a user in ANOTHER business is stripped by the BEFORE trigger
--      and produces no notification;
--   2. a mention of a colleague in the SAME business is kept and notified;
--   3. notification_preferences.mentions = FALSE suppresses the notification;
--   4. a comment cannot be inserted into a business the caller does not belong to;
--   5. the trigger functions cannot be invoked directly by a client.

BEGIN;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES ('f9000000-0000-7000-8000-000000000001', 'Mention Isolation Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('f9000000-0000-7000-8000-000000000002', 'Mention A', 'f9000000-0000-7000-8000-000000000001'),
    ('f9000000-0000-7000-8000-000000000003', 'Mention B', 'f9000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('f9000000-0000-7000-8000-000000000004', 'mention-actor@probe.test'),
    ('f9000000-0000-7000-8000-000000000005', 'mention-colleague@probe.test'),
    ('f9000000-0000-7000-8000-000000000006', 'mention-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('f9000000-0000-7000-8000-000000000007', 'f9000000-0000-7000-8000-000000000002', 'f9000000-0000-7000-8000-000000000004', 'Actor', 'Mention Actor', 'mention-actor@probe.test', 'owner', 'owner', true, true),
    ('f9000000-0000-7000-8000-000000000008', 'f9000000-0000-7000-8000-000000000002', 'f9000000-0000-7000-8000-000000000005', 'Colleague', 'Mention Colleague', 'mention-colleague@probe.test', 'staff', 'staff', true, true),
    ('f9000000-0000-7000-8000-000000000009', 'f9000000-0000-7000-8000-000000000003', 'f9000000-0000-7000-8000-000000000006', 'Foreign', 'Mention Foreign', 'mention-foreign@probe.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ---------- 1 + 2: forged cross-tenant mention is stripped ----------
DO $test$
DECLARE
  v_mentions uuid[];
  v_colleague_notifications int;
  v_foreign_notifications int;
BEGIN
  IF to_regprocedure('public.notify_comment_mentions()') IS NULL THEN
    RAISE EXCEPTION 'TEST SETUP: notify_comment_mentions() is absent — apply 20261008200000 first';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);

  INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id, mentions)
  VALUES (
    'f9000000-0000-7000-8000-00000000000a',
    'f9000000-0000-7000-8000-000000000002',
    'f9000000-0000-7000-8000-000000000004',
    'hello',
    'deal', 'f9000000-0000-7000-8000-00000000000b',
    ARRAY['f9000000-0000-7000-8000-000000000005'::uuid,   -- colleague, same business
          'f9000000-0000-7000-8000-000000000006'::uuid]   -- foreign user, business B
  );

  SELECT mentions INTO v_mentions FROM public.comments WHERE id = 'f9000000-0000-7000-8000-00000000000a';

  IF NOT ('f9000000-0000-7000-8000-000000000005' = ANY(v_mentions)) THEN
    RAISE EXCEPTION 'TEST FAIL: same-business mention was stripped';
  END IF;
  IF 'f9000000-0000-7000-8000-000000000006' = ANY(v_mentions) THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant mention survived sanitisation';
  END IF;

  SELECT count(*) INTO v_colleague_notifications FROM public.notifications
   WHERE user_id = 'f9000000-0000-7000-8000-000000000005' AND type = 'mention';
  SELECT count(*) INTO v_foreign_notifications FROM public.notifications
   WHERE user_id = 'f9000000-0000-7000-8000-000000000006' AND type = 'mention';

  IF v_colleague_notifications < 1 THEN
    RAISE EXCEPTION 'TEST FAIL: same-business mention produced no notification';
  END IF;
  IF v_foreign_notifications <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant notification was created (% rows)', v_foreign_notifications;
  END IF;
END $test$;

-- ---------- 3: preference suppresses ----------
DO $test$
DECLARE v_count int;
BEGIN
  INSERT INTO public.notification_preferences (user_id, mentions)
  VALUES ('f9000000-0000-7000-8000-000000000005', FALSE)
  ON CONFLICT (user_id) DO UPDATE SET mentions = FALSE;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);

  INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id, mentions)
  VALUES ('f9000000-0000-7000-8000-00000000000c',
          'f9000000-0000-7000-8000-000000000002',
          'f9000000-0000-7000-8000-000000000004',
          'second', 'deal', 'f9000000-0000-7000-8000-00000000000b',
          ARRAY['f9000000-0000-7000-8000-000000000005'::uuid]);

  SELECT count(*) INTO v_count FROM public.notifications
   WHERE user_id = 'f9000000-0000-7000-8000-000000000005' AND type = 'mention'
     AND data->>'comment_id' = 'f9000000-0000-7000-8000-00000000000c';

  IF v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: mention notification sent despite mentions = FALSE';
  END IF;
END $test$;

-- ---------- 4: cannot write into a foreign business ----------
DO $test$
DECLARE v_rows int;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','f9000000-0000-7000-8000-000000000004','role','authenticated')::text, false);

  BEGIN
    INSERT INTO public.comments (id, business_id, user_id, content, entity_type, entity_id)
    VALUES ('f9000000-0000-7000-8000-00000000000d',
            'f9000000-0000-7000-8000-000000000003',   -- business B, caller is in A
            'f9000000-0000-7000-8000-000000000004',
            'forged', 'deal', 'f9000000-0000-7000-8000-00000000000b');
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN
      RAISE EXCEPTION 'TEST FAIL: comment inserted into a foreign business';
    END IF;
  EXCEPTION WHEN insufficient_privilege OR check_violation THEN
    NULL;  -- expected: RLS refused the row
  END;
END $test$;

-- ---------- 5: trigger functions are not directly invocable ----------
DO $test$
BEGIN
  BEGIN
    PERFORM public.notify_comment_mentions();
    RAISE EXCEPTION 'TEST FAIL: notify_comment_mentions() ran outside a trigger';
  EXCEPTION WHEN others THEN
    IF SQLERRM LIKE 'TEST FAIL%' THEN RAISE; END IF;
  END;
END $test$;

DO $$ BEGIN RAISE NOTICE '55_comment_mention_isolation: ALL CHECKS PASSED'; END $$;

ROLLBACK;
