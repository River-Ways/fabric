\set ON_ERROR_STOP on

-- Public portal RPCs are deliberately anonymous bearer-token entry points.
-- The token is the credential: short, unknown, expired, pending, and replayed
-- tokens must not grant access or mutate invitation state.
BEGIN;

DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_business uuid := gen_random_uuid();
  v_pending_id uuid := gen_random_uuid();
  v_expired_id uuid := gen_random_uuid();
  v_accepted_id uuid := gen_random_uuid();
  v_unaccepted_id uuid := gen_random_uuid();
  v_pending_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_expired_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_accepted_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_unknown_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_valid_session_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_expired_session_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_pending_session_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_result uuid;
  v_status text;
  v_accepted_at timestamptz;
  v_count integer;
  v_returned_invitation uuid;
  v_returned_business uuid;
  v_returned_email text;
  v_can_invoices boolean;
  v_can_quotes boolean;
  v_can_projects boolean;
  v_can_tickets boolean;
  v_last_active timestamptz;
BEGIN
  IF NOT has_function_privilege('anon', 'public.accept_portal_invitation(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must retain the public portal invitation bearer-token grant';
  END IF;
  IF NOT has_function_privilege('anon', 'public.verify_portal_session(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must retain the public portal session bearer-token grant';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.accept_portal_invitation(text)'::regprocedure
      AND p.prosecdef
      AND array_to_string(p.proconfig, ',') LIKE '%search_path=public%'
  ) THEN
    RAISE EXCEPTION 'accept_portal_invitation must remain SECURITY DEFINER with a fixed search_path';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.verify_portal_session(text)'::regprocedure
      AND p.prosecdef
      AND array_to_string(p.proconfig, ',') LIKE '%search_path=public%'
  ) THEN
    RAISE EXCEPTION 'verify_portal_session must remain SECURITY DEFINER with a fixed search_path';
  END IF;

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'Portal bearer-token contract');
  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (v_business, 'Portal bearer-token contract', v_org);

  INSERT INTO public.portal_invitations
    (id, business_id, email, name, token, status, expires_at,
     can_view_invoices, can_view_quotes, can_view_projects, can_submit_tickets)
  VALUES
    (v_pending_id, v_business, 'pending-portal@example.invalid', 'Pending portal',
     v_pending_token, 'pending', now() + interval '1 day', true, false, true, false),
    (v_expired_id, v_business, 'expired-portal@example.invalid', 'Expired portal',
     v_expired_token, 'pending', now() - interval '1 day', true, true, false, true),
    (v_accepted_id, v_business, 'accepted-portal@example.invalid', 'Accepted portal',
     v_accepted_token, 'accepted', now() + interval '1 day', true, true, false, true),
    (v_unaccepted_id, v_business, 'unaccepted-portal@example.invalid', 'Unaccepted portal',
     replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 'pending',
     now() + interval '1 day', true, false, false, false);

  -- Invalid, unknown, and expired invitation tokens are inert.
  IF public.accept_portal_invitation('short') IS NOT NULL THEN
    RAISE EXCEPTION 'short invitation token was accepted';
  END IF;
  IF public.accept_portal_invitation(v_unknown_token) IS NOT NULL THEN
    RAISE EXCEPTION 'unknown invitation token was accepted';
  END IF;
  IF public.accept_portal_invitation(v_expired_token) IS NOT NULL THEN
    RAISE EXCEPTION 'expired invitation token was accepted';
  END IF;
  SELECT status, accepted_at INTO v_status, v_accepted_at
  FROM public.portal_invitations WHERE id = v_expired_id;
  IF v_status <> 'pending' OR v_accepted_at IS NOT NULL THEN
    RAISE EXCEPTION 'expired invitation token mutated invitation state';
  END IF;

  -- A valid pending token accepts exactly once.
  v_result := public.accept_portal_invitation(v_pending_token);
  IF v_result IS DISTINCT FROM v_pending_id THEN
    RAISE EXCEPTION 'valid invitation token did not accept the expected invitation';
  END IF;
  IF public.accept_portal_invitation(v_pending_token) IS NOT NULL THEN
    RAISE EXCEPTION 'accepted invitation token was replayable';
  END IF;
  SELECT status, accepted_at INTO v_status, v_accepted_at
  FROM public.portal_invitations WHERE id = v_pending_id;
  IF v_status <> 'accepted' OR v_accepted_at IS NULL THEN
    RAISE EXCEPTION 'valid invitation did not reach accepted state';
  END IF;

  INSERT INTO public.portal_sessions
    (invitation_id, token, expires_at, last_active_at)
  VALUES
    (v_accepted_id, v_valid_session_token, now() + interval '1 day', now() - interval '1 day'),
    (v_accepted_id, v_expired_session_token, now() - interval '1 day', now() - interval '2 days'),
    (v_unaccepted_id, v_pending_session_token, now() + interval '1 day', now() - interval '1 day');

  -- Short, unknown, expired, and not-yet-accepted sessions disclose no portal.
  SELECT count(*) INTO v_count FROM public.verify_portal_session('short');
  IF v_count <> 0 THEN RAISE EXCEPTION 'short session token returned a portal session'; END IF;
  SELECT count(*) INTO v_count FROM public.verify_portal_session(v_unknown_token);
  IF v_count <> 0 THEN RAISE EXCEPTION 'unknown session token returned a portal session'; END IF;
  SELECT count(*) INTO v_count FROM public.verify_portal_session(v_expired_session_token);
  IF v_count <> 0 THEN RAISE EXCEPTION 'expired session token returned a portal session'; END IF;
  SELECT last_active_at INTO v_last_active
  FROM public.portal_sessions WHERE token = v_expired_session_token;
  IF v_last_active > now() - interval '2 days' THEN
    RAISE EXCEPTION 'expired session token unexpectedly refreshed activity';
  END IF;
  SELECT count(*) INTO v_count FROM public.verify_portal_session(v_pending_session_token);
  IF v_count <> 0 THEN RAISE EXCEPTION 'pending invitation session returned a portal session'; END IF;

  SELECT invitation_id, business_id, email, can_view_invoices, can_view_quotes,
         can_view_projects, can_submit_tickets
    INTO v_returned_invitation, v_returned_business, v_returned_email,
         v_can_invoices, v_can_quotes, v_can_projects, v_can_tickets
  FROM public.verify_portal_session(v_valid_session_token);
  IF v_returned_invitation IS DISTINCT FROM v_accepted_id
     OR v_returned_business IS DISTINCT FROM v_business
     OR v_returned_email IS DISTINCT FROM 'accepted-portal@example.invalid'
     OR v_can_invoices IS DISTINCT FROM true
     OR v_can_quotes IS DISTINCT FROM true
     OR v_can_projects IS DISTINCT FROM false
     OR v_can_tickets IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'valid portal session returned incorrect scope or permissions';
  END IF;

  SELECT last_active_at INTO v_last_active
  FROM public.portal_sessions WHERE token = v_valid_session_token;
  IF v_last_active <= now() - interval '1 day' THEN
    RAISE EXCEPTION 'valid portal session activity was not refreshed';
  END IF;

  RAISE NOTICE 'portal bearer-token contract PASS';
END
$test$;

ROLLBACK;

SELECT 'PUBLIC PORTAL BEARER-TOKEN CONTRACT PASS' AS result;
