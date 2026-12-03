-- Browser users may enqueue only their own verified owner welcome event.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email, email_confirmed_at)
VALUES
  ('c2880000-0000-4000-8000-000000000001', 'welcome-owner@policy-test.invalid', now()),
  ('c2880000-0000-4000-8000-000000000002', 'welcome-staff@policy-test.invalid', now()),
  ('c2880000-0000-4000-8000-000000000003', 'welcome-unverified@policy-test.invalid', NULL)
ON CONFLICT (id) DO UPDATE
SET email = EXCLUDED.email,
    email_confirmed_at = EXCLUDED.email_confirmed_at;

INSERT INTO public.organizations (id, name)
VALUES ('a2880000-0000-4000-8000-000000000001', 'Welcome Queue Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, base_currency)
VALUES ('b2880000-0000-4000-8000-000000000001', 'Welcome Queue Test Business', 'a2880000-0000-4000-8000-000000000001', 'NGN')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('d2880000-0000-4000-8000-000000000001', 'b2880000-0000-4000-8000-000000000001', 'c2880000-0000-4000-8000-000000000001', 'Welcome Owner', 'Welcome Owner', 'welcome-owner@policy-test.invalid', 'owner', 'owner', true, true),
  ('d2880000-0000-4000-8000-000000000002', 'b2880000-0000-4000-8000-000000000001', 'c2880000-0000-4000-8000-000000000002', 'Welcome Staff', 'Welcome Staff', 'welcome-staff@policy-test.invalid', 'staff', 'staff', true, true),
  ('d2880000-0000-4000-8000-000000000003', 'b2880000-0000-4000-8000-000000000001', 'c2880000-0000-4000-8000-000000000003', 'Unverified Owner', 'Unverified Owner', 'welcome-unverified@policy-test.invalid', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

DO $privileges$
BEGIN
  IF has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Generic queue_email remains executable by browser roles';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Trusted service_role lost generic lifecycle email execution';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.queue_owner_welcome_email()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.queue_owner_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Narrow owner welcome RPC grants are incorrect';
  END IF;
END;
$privileges$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"c2880000-0000-4000-8000-000000000002","role":"authenticated"}', true);
DO $staff$
DECLARE v_event_id uuid;
BEGIN
  v_event_id := public.queue_owner_welcome_email();
  IF v_event_id IS NOT NULL THEN
    RAISE EXCEPTION 'Ordinary staff unexpectedly queued an owner welcome event';
  END IF;
END;
$staff$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"c2880000-0000-4000-8000-000000000003","role":"authenticated"}', true);
DO $unverified$
DECLARE v_event_id uuid;
BEGIN
  v_event_id := public.queue_owner_welcome_email();
  IF v_event_id IS NOT NULL THEN
    RAISE EXCEPTION 'Unverified owner unexpectedly queued a welcome event';
  END IF;
END;
$unverified$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"c2880000-0000-4000-8000-000000000001","role":"authenticated"}', true);
DO $owner$
DECLARE
  v_event_id uuid;
  v_retry_event_id uuid;
  v_count integer;
  v_recipient text;
  v_business_id uuid;
  v_user_id uuid;
BEGIN
  v_event_id := public.queue_owner_welcome_email();
  IF v_event_id IS NULL THEN
    RAISE EXCEPTION 'Verified business owner did not receive a welcome queue event';
  END IF;

  -- Repeated calls must return the original event rather than fan out
  -- duplicate welcome messages or create an email-spam primitive.
  v_retry_event_id := public.queue_owner_welcome_email();
  IF v_retry_event_id IS DISTINCT FROM v_event_id THEN
    RAISE EXCEPTION 'Repeated owner welcome call created a second email event';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.email_events
  WHERE business_id = 'b2880000-0000-4000-8000-000000000001'
    AND user_id = 'c2880000-0000-4000-8000-000000000001'
    AND template = 'welcome';

  SELECT recipient, business_id, user_id
    INTO v_recipient, v_business_id, v_user_id
    FROM public.email_events
   WHERE id = v_event_id
     AND template = 'welcome';

  IF v_count <> 1
     OR v_recipient <> 'welcome-owner@policy-test.invalid'
     OR v_business_id <> 'b2880000-0000-4000-8000-000000000001'
     OR v_user_id <> 'c2880000-0000-4000-8000-000000000001' THEN
    RAISE EXCEPTION 'Welcome event escaped the authenticated owner identity or tenant';
  END IF;

  RAISE NOTICE 'PASS: only a verified owner can queue a server-derived tenant-scoped welcome event';
END;
$owner$;

RESET ROLE;
ROLLBACK;
