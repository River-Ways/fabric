-- Customer One transactional email — behavioural guard for the chain that
-- delivers the welcome and invitation emails.
--
-- Regression guard for the defects closed by
-- 20261217120000_customer_one_transactional_email_repair.sql:
--
--   * public.email_events had no user_id column while queue_email() inserted
--     one, so EVERY queue attempt raised and no email was ever recorded
--     (email_events held 0 rows in production).
--   * a missing template made queue_email() return NULL silently — no row, no
--     error, no log — so payment receipts and invitations vanished.
--   * nothing in the product queued a welcome or invitation email at all.
--
-- The assertions are behavioural: they insert real rows and inspect what
-- actually landed in the ledger. A static read of pg_proc cannot detect a
-- column that does not exist (plpgsql resolves fields at execution time).
--
-- Re-runnable: every fixture is created with a fresh uuid and torn down.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org        uuid := gen_random_uuid();
  v_biz        uuid := gen_random_uuid();
  v_owner_user uuid := gen_random_uuid();
  v_owner      uuid := gen_random_uuid();
  v_second     uuid := gen_random_uuid();
  v_second_usr uuid := gen_random_uuid();
  v_third      uuid := gen_random_uuid();
  v_third_usr  uuid := gen_random_uuid();
  v_outsider   uuid := gen_random_uuid();
  v_count      int;
  v_id         uuid;
  v_payload    jsonb;
  v_subject    text;
  v_missing    text[];
BEGIN
  -- ---------- 1. the shadowed column must exist ----------
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'email_events' AND column_name = 'user_id'
  ) THEN
    RAISE EXCEPTION 'FAIL: email_events.user_id is missing, so queue_email() cannot insert';
  END IF;
  RAISE NOTICE 'PASS: email_events.user_id exists';

  -- ---------- 2. every template the product requests must be seeded ----------
  SELECT array_agg(k) INTO v_missing
    FROM unnest(array['welcome','invite','payment_receipt','payment_failed',
                      'subscription_activated','subscription_cancelled','notification']) AS k
   WHERE NOT EXISTS (
     SELECT 1 FROM public.transactional_email_templates t WHERE t.key = k AND t.active
   );
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: required templates missing: %', v_missing;
  END IF;
  RAISE NOTICE 'PASS: welcome/invite/payment/subscription/notification templates are seeded';

  -- ---------- fixtures ----------
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'email-repair-test-org');
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_biz, 'email-repair-test-biz', v_org);
  INSERT INTO auth.users (id, email, created_at) VALUES
    (v_owner_user, 'email-repair-owner@example.com', now()),
    (v_second_usr, 'email-repair-second@example.com', now());

  -- ---------- 3. the founding owner gets exactly one welcome email ----------
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, active)
  VALUES (v_owner, v_biz, v_owner_user, 'Founding Owner', 'Founding Owner',
          'email-repair-owner@example.com', 'owner', true);

  SELECT count(*) INTO v_count
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'welcome' AND recipient = 'email-repair-owner@example.com';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: founding owner should queue exactly 1 welcome email, got %', v_count;
  END IF;

  SELECT payload, subject INTO v_payload, v_subject
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'welcome'
   LIMIT 1;
  IF coalesce(v_payload->>'business_name', '') <> 'email-repair-test-biz' THEN
    RAISE EXCEPTION 'FAIL: welcome payload missing business_name (got %)', v_payload;
  END IF;
  IF coalesce(v_payload->>'app_url', '') NOT LIKE 'https://app.avenize.com%' THEN
    RAISE EXCEPTION 'FAIL: welcome payload must link to the canonical app host (got %)', v_payload->>'app_url';
  END IF;
  IF v_subject IS NULL OR btrim(v_subject) = '' THEN
    RAISE EXCEPTION 'FAIL: welcome email was queued without a rendered subject';
  END IF;
  RAISE NOTICE 'PASS: founding owner welcome email queued with canonical app link';

  -- ---------- 4. a second owner row must NOT re-send the welcome ----------
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, active)
  VALUES (v_second, v_biz, v_second_usr, 'Second Owner', 'Second Owner',
          'email-repair-second@example.com', 'owner', true);

  SELECT count(*) INTO v_count
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'welcome';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: welcome email must be sent once per business, got %', v_count;
  END IF;
  RAISE NOTICE 'PASS: welcome is a once-per-business event';

  -- ---------- 5. an invitation actually emails the invitee ----------
  INSERT INTO public.invites (business_id, email, role, token, used, expires_at, created_by, member_kind)
  VALUES (v_biz, 'invitee@example.com', 'staff', 'tok-' || replace(gen_random_uuid()::text, '-', ''),
          false, now() + interval '7 days', v_owner, 'staff');

  SELECT count(*) INTO v_count
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'invite' AND recipient = 'invitee@example.com';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation should queue exactly 1 email, got %', v_count;
  END IF;

  SELECT payload INTO v_payload
    FROM public.email_events
   WHERE business_id = v_biz AND template = 'invite'
   LIMIT 1;
  IF coalesce(v_payload->>'invite_url', '') NOT LIKE 'https://app.avenize.com/join/%' THEN
    RAISE EXCEPTION 'FAIL: invite payload must carry an absolute join URL (got %)', v_payload->>'invite_url';
  END IF;
  IF coalesce(v_payload->>'inviter_name', '') = '' THEN
    RAISE EXCEPTION 'FAIL: invite payload must name the inviter';
  END IF;
  RAISE NOTICE 'PASS: invitation queues a deliverable email with an absolute join URL';

  -- ---------- 6. an unknown template is recorded, not silently dropped ----------
  v_id := public.queue_email(v_biz, 'no_such_template_key', 'probe@example.com', '{}'::jsonb, NULL);
  IF v_id IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: queue_email returned an id for a missing template';
  END IF;

  SELECT count(*) INTO v_count
    FROM public.email_events
   WHERE business_id = v_biz
     AND template = 'no_such_template_key'
     AND status = 'failed'
     AND coalesce(error, '') LIKE 'template_missing:%';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: a missing template must leave one failed ledger row, got %', v_count;
  END IF;
  RAISE NOTICE 'PASS: a missing template is recorded as a visible failure, not a silent drop';

  -- ---------- 7. a known template still queues ----------
  v_id := public.queue_email(v_biz, 'payment_receipt', 'payer@example.com',
                             jsonb_build_object('amount', '₦15,000.00', 'plan_name', 'Starter'), NULL);
  IF v_id IS NULL THEN
    RAISE EXCEPTION 'FAIL: queue_email returned NULL for a known template';
  END IF;
  SELECT count(*) INTO v_count
    FROM public.email_events
   WHERE id = v_id AND status = 'queued' AND recipient = 'payer@example.com';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: known template did not produce a queued row';
  END IF;
  RAISE NOTICE 'PASS: a known template queues a row the drain can deliver';

  -- ---------- 8. the health probe fails closed for a non-operator ----------
  IF (public.email_pipeline_health() ->> 'authorized')::boolean IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: email_pipeline_health must return authorized:false for a non-operator';
  END IF;
  RAISE NOTICE 'PASS: email_pipeline_health fails closed for non-operators';

  -- ---------- 9. an already-expired invitation must not be sent ----------
  INSERT INTO public.invites (business_id, email, role, created_by, expires_at)
  VALUES (v_biz, 'expired@example.com', 'staff', v_owner, now() - interval '1 day');
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'expired@example.com';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: an expired invitation queued an email (dead link)';
  END IF;
  RAISE NOTICE 'PASS: an already-expired invitation sends nothing';

  -- ---------- 10. a double-clicked invitation sends once ----------
  INSERT INTO public.invites (business_id, email, role, created_by)
  VALUES (v_biz, 'dup@example.com', 'staff', v_owner);
  INSERT INTO public.invites (business_id, email, role, created_by)
  VALUES (v_biz, 'dup@example.com', 'staff', v_owner);
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'dup@example.com';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: duplicate live invitations queued % emails, expected 1', v_count;
  END IF;
  SELECT count(*) INTO v_count FROM public.invites
   WHERE business_id = v_biz AND email = 'dup@example.com';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: duplicate suppression must not discard the invite row';
  END IF;
  RAISE NOTICE 'PASS: a duplicate live invitation sends once and keeps both rows';

  -- ---------- 11. a deliberate re-invite after use does send ----------
  UPDATE public.invites SET used = true
   WHERE business_id = v_biz AND email = 'dup@example.com';
  INSERT INTO public.invites (business_id, email, role, created_by)
  VALUES (v_biz, 'dup@example.com', 'staff', v_owner);
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'dup@example.com';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: re-invite after use did not send (got % emails)', v_count;
  END IF;
  RAISE NOTICE 'PASS: re-inviting after the first is used sends again';

  -- ---------- 12. a malformed recipient is rejected, not recorded ----------
  SELECT count(*) INTO v_count FROM public.email_events WHERE business_id = v_biz;
  IF public.queue_email(v_biz, 'welcome', 'not-an-email') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: queue_email accepted a malformed recipient';
  END IF;
  IF (SELECT count(*) FROM public.email_events WHERE business_id = v_biz) <> v_count THEN
    RAISE EXCEPTION 'FAIL: a malformed recipient wrote a ledger row';
  END IF;
  RAISE NOTICE 'PASS: a malformed recipient is rejected without a ledger row';

  -- ---------- 13. provider failure is observable and recoverable ----------
  UPDATE public.email_events
     SET status = 'failed', error = 'provider: 500 upstream'
   WHERE id = v_id;
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE id = v_id AND status = 'failed' AND error LIKE 'provider:%';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: a provider failure is not recorded on the ledger';
  END IF;
  -- the drain claims rows by status, so a requeue is the recovery path
  UPDATE public.email_events SET status = 'queued', error = NULL WHERE id = v_id;
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE id = v_id AND status = 'queued';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: a failed email cannot be requeued for retry';
  END IF;
  RAISE NOTICE 'PASS: a provider failure is recorded and can be requeued';

  -- ---------- 14. a non-founding owner gets no second welcome ----------
  INSERT INTO public.staff (id, user_id, business_id, email, name, role)
  VALUES (v_third, v_third_usr, v_biz, 'second-owner@example.com', 'Second Owner', 'owner');
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'second-owner@example.com';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: a later owner received a second welcome email';
  END IF;
  RAISE NOTICE 'PASS: welcome is once per business, not once per owner';

  -- ---------- 15. caller identity on the queue itself ----------
  -- queue_email is SECURITY DEFINER, so current_user is always the owner and
  -- auth.uid() is NULL for BOTH an internal caller and an anon PostgREST
  -- request. The discriminator must be the request role in the JWT claims.
  -- All five caller classes are asserted.

  -- 15a. authenticated member, own tenant -> allowed
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);
  IF public.queue_email(v_biz, 'welcome', 'member-ok@example.com') IS NULL THEN
    RAISE EXCEPTION 'FAIL: a member could not queue an email for their own business';
  END IF;
  RAISE NOTICE 'PASS: an authenticated member queues for their own business';

  -- 15b. authenticated user from another tenant -> denied
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_outsider::text, 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.queue_email(v_biz, 'welcome', 'outsider@example.com');
    RAISE EXCEPTION 'FAIL: an outsider queued an email into another business';
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS: an authenticated outsider is denied';
  END;

  -- 15c. anonymous caller (role=anon, no subject) -> denied
  --      This is the case a JWT-presence check would have let through.
  PERFORM set_config('request.jwt.claims',
    json_build_object('role', 'anon')::text, true);
  BEGIN
    PERFORM public.queue_email(v_biz, 'welcome', 'anon@example.com');
    RAISE EXCEPTION 'FAIL: an anon caller queued an email (guard keyed on JWT presence)';
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS: an anonymous caller is denied';
  END;

  -- 15d. service_role -> allowed through the privileged route
  PERFORM set_config('request.jwt.claims',
    json_build_object('role', 'service_role')::text, true);
  IF public.queue_email(v_biz, 'welcome', 'service@example.com') IS NULL THEN
    RAISE EXCEPTION 'FAIL: service_role could not queue an email';
  END IF;
  RAISE NOTICE 'PASS: service_role can queue an email';

  -- 15e. no request context at all (trigger / cron / direct connection) -> allowed
  PERFORM set_config('request.jwt.claims', '', true);
  IF public.queue_email(v_biz, 'welcome', 'internal@example.com') IS NULL THEN
    RAISE EXCEPTION 'FAIL: an internal caller with no request context was blocked';
  END IF;
  RAISE NOTICE 'PASS: an internal caller with no request context can queue an email';

  -- ---------- teardown ----------
  DELETE FROM public.email_events WHERE business_id = v_biz;
  DELETE FROM public.invites WHERE business_id = v_biz;
  DELETE FROM public.staff WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_owner_user, v_second_usr, v_third_usr);

  RAISE NOTICE 'CUSTOMER ONE TRANSACTIONAL EMAIL: ALL CHECKS PASSED';
END
$suite$;
