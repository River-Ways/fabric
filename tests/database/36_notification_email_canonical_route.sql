-- Notification email must reach the canonical transactional rail.
--
-- Regression guard for the defect closed by
-- zzzzzzzzzzzzzzzzzzzzzzz_notification_email_canonical_route.sql:
-- `notify_email_channel()` posted to a deleted Supabase project
-- (avnenzpwqcnqvxwvtsqb, no DNS) and a deleted edge function
-- (send-email-notification, 404), so every email-channel notification was
-- silently dropped. `notifications.channel` defaults to 'both', so this was the
-- common path, not an edge case.
--
-- The assertions are behavioural: they insert a real notification and inspect
-- what actually landed in the email ledger. A static scan of pg_proc would not
-- catch a future re-introduction of a hardcoded host.
--
-- Re-runnable: fixtures use a fresh org/business per run and are torn down.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org      uuid := gen_random_uuid();
  v_biz      uuid := gen_random_uuid();
  v_user     uuid := gen_random_uuid();
  v_staff    uuid := gen_random_uuid();
  v_notif    uuid;
  v_def      text;
  v_queued   int;
  v_events   int;
  v_template text;
  v_recipient text;
BEGIN
  -- ---------- 0. the dead target must be gone from the stored body ----------
  SELECT pg_get_functiondef('public.notify_email_channel()'::regprocedure) INTO v_def;

  IF position('avnenzpwqcnqvxwvtsqb' IN v_def) > 0 THEN
    RAISE EXCEPTION 'FAIL: notify_email_channel() still references the deleted project ref';
  END IF;
  IF position('send-email-notification' IN v_def) > 0 THEN
    RAISE EXCEPTION 'FAIL: notify_email_channel() still references the deleted edge function';
  END IF;
  IF position('queue_email' IN v_def) = 0 THEN
    RAISE EXCEPTION 'FAIL: notify_email_channel() does not use the canonical queue_email rail';
  END IF;
  RAISE NOTICE 'PASS: no hardcoded host/function; canonical queue_email rail in use';

  -- ---------- 1. the template the ledger needs exists and is active ----------
  SELECT key INTO v_template
    FROM public.transactional_email_templates
   WHERE key = 'notification_alert' AND active;
  IF v_template IS NULL THEN
    RAISE EXCEPTION 'FAIL: notification_alert template missing/inactive — queue_email would no-op';
  END IF;
  RAISE NOTICE 'PASS: notification_alert template is active';

  -- ---------- fixtures ----------
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'notif-email-test-org');

  -- The business-owner identity the notification targets. Only the columns the
  -- ci_shim exposes are used, so the suite runs on bare Postgres as well as
  -- Supabase.
  INSERT INTO auth.users (id, email, created_at)
  VALUES (v_user, 'notif-email-test@example.com', now());

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (v_biz, 'notif-email-test-biz', v_org);

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, active)
  VALUES (v_staff, v_biz, v_user, 'Test Owner', 'Test Owner',
          'notif-email-test@example.com', 'owner', true);

  -- ---------- 2. an email-channel notification reaches the ledger ----------
  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_biz, v_staff, v_user, 'test', 'Invoice overdue', 'Invoice INV-1 is 12 days overdue',
          'payment', 'both')
  RETURNING id INTO v_notif;

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz
     AND template = 'notification_alert'
     AND recipient = 'notif-email-test@example.com';
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: expected 1 queued email_events row, found %', v_queued;
  END IF;

  SELECT recipient INTO v_recipient
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'notification_alert'
   LIMIT 1;
  IF v_recipient IS DISTINCT FROM 'notif-email-test@example.com' THEN
    RAISE EXCEPTION 'FAIL: wrong recipient resolved: %', v_recipient;
  END IF;
  RAISE NOTICE 'PASS: email-channel notification queued to the canonical ledger';

  -- The queued row carries the notification text, not an empty payload.
  SELECT count(*) INTO v_events
    FROM public.email_events
   WHERE business_id = v_biz
     AND payload->>'title' = 'Invoice overdue'
     AND payload->>'message' LIKE '%overdue%';
  IF v_events <> 1 THEN
    RAISE EXCEPTION 'FAIL: queued payload does not carry the notification title/message';
  END IF;
  RAISE NOTICE 'PASS: payload carries the real notification content';

  -- ---------- 3. in-app-only notifications must NOT email ----------
  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_biz, v_staff, v_user, 'test', 'In-app only', 'no email expected', 'system', 'in_app');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'title' = 'In-app only';
  IF v_queued <> 0 THEN
    RAISE EXCEPTION 'FAIL: in_app notification was emailed';
  END IF;
  RAISE NOTICE 'PASS: in_app notifications are not emailed';

  -- ---------- 4. an explicit email opt-out is respected ----------
  INSERT INTO public.notification_preferences (user_id, email_enabled) VALUES (v_user, false);

  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_biz, v_staff, v_user, 'test', 'Opted out', 'must not email', 'system', 'email');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'title' = 'Opted out';
  IF v_queued <> 0 THEN
    RAISE EXCEPTION 'FAIL: emailed a user who opted out';
  END IF;
  RAISE NOTICE 'PASS: master email opt-out is respected';

  -- ---------- 4b. a PER-CATEGORY opt-out is respected ----------
  -- The preference UI toggles email_tasks/email_payments/... per category, not
  -- only the master switch. A payment notification must still send while the
  -- task category is switched off.
  UPDATE public.notification_preferences
     SET email_enabled = true, email_tasks = false
   WHERE user_id = v_user;

  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_biz, v_staff, v_user, 'test', 'Task assigned', 'must not email', 'task', 'both');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'title' = 'Task assigned';
  IF v_queued <> 0 THEN
    RAISE EXCEPTION 'FAIL: emailed a category the user switched off';
  END IF;

  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_biz, v_staff, v_user, 'test', 'Payment received', 'must email', 'payment', 'both');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'title' = 'Payment received';
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: suppressed an enabled category (% queued)', v_queued;
  END IF;
  RAISE NOTICE 'PASS: per-category email preference is respected';

  -- ---------- 4c. an unmodelled category defaults to send, not suppress ----------
  -- Product code often leaves category NULL (it writes a free-text `type`).
  -- Absence of a preference is not an opt-out.
  INSERT INTO public.notifications (business_id, staff_id, user_id, type, title, message, channel)
  VALUES (v_biz, v_staff, v_user, 'meeting', 'Meeting invite', 'must email', 'both');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'title' = 'Meeting invite';
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: suppressed a NULL-category notification (% queued)', v_queued;
  END IF;
  RAISE NOTICE 'PASS: NULL/unmodelled category defaults to send';

  -- ---------- 4d. the hand-off is recorded, and the guard prevents a duplicate ----------
  -- email_sent must be set so the trigger's own guard is meaningful, and the
  -- ledger must carry the notification id so a re-fire cannot queue a second
  -- message.
  SELECT count(*) INTO v_queued
    FROM public.notifications n
   WHERE n.id = v_notif
     AND n.email_sent IS TRUE
     AND n.email_sent_at IS NOT NULL;
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: email_sent / email_sent_at not recorded after the hand-off';
  END IF;

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'notification_id' = v_notif::text;
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: ledger row does not carry the notification id (guard key)';
  END IF;

  -- Real re-fire test: pre-seed the ledger for a notification id, then insert a
  -- notification with that id. The fan-out must detect the existing ledger row
  -- and NOT queue a second message. This exercises the idempotency guard
  -- directly rather than relying on email_sent alone.
  v_notif := gen_random_uuid();
  INSERT INTO public.email_events (business_id, user_id, template, recipient, subject, payload, status)
  VALUES (v_biz, v_user, 'notification_alert', 'notif-email-test@example.com',
          'pre-seeded', jsonb_build_object('notification_id', v_notif::text), 'queued');

  INSERT INTO public.notifications (id, business_id, staff_id, user_id, type, title, message, category, channel)
  VALUES (v_notif, v_biz, v_staff, v_user, 'test', 'Re-fire guard', 'must not duplicate', 'system', 'both');

  SELECT count(*) INTO v_queued
    FROM public.email_events
   WHERE business_id = v_biz AND payload->>'notification_id' = v_notif::text;
  IF v_queued <> 1 THEN
    RAISE EXCEPTION 'FAIL: idempotency guard let a duplicate through (% rows)', v_queued;
  END IF;
  RAISE NOTICE 'PASS: hand-off recorded; a re-fire does not duplicate';

  -- ---------- 5. a notification failure must never break the insert ----------
  -- No recipient (no staff row, no auth identity) must not raise.
  INSERT INTO public.notifications (business_id, type, title, message, category, channel)
  VALUES (v_biz, 'test', 'No recipient', 'must not raise', 'system', 'both');
  RAISE NOTICE 'PASS: a recipient-less notification still inserts (fan-out never breaks the write)';

  -- ---------- teardown (children first; the fan-out has already run) ----------
  DELETE FROM public.email_events WHERE business_id = v_biz;
  DELETE FROM public.notification_preferences WHERE user_id = v_user;
  DELETE FROM public.notifications WHERE business_id = v_biz;
  DELETE FROM public.staff WHERE id = v_staff;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id = v_user;

  RAISE NOTICE 'NOTIFICATION EMAIL CANONICAL ROUTE: ALL CHECKS PASSED';
END
$suite$;
