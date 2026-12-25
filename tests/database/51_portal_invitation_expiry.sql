-- The anonymous portal invitation acceptance RPC is a bearer-token flow.
-- Expired tokens must never transition a pending invitation to accepted.
BEGIN;

DO $$
DECLARE
  v_business_id UUID;
BEGIN
  SELECT id INTO v_business_id
  FROM public.businesses
  ORDER BY created_at
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'portal invitation expiry test requires an existing business fixture';
  END IF;

  INSERT INTO public.portal_invitations
    (business_id, email, token, expires_at, status)
  VALUES
    (v_business_id, 'expired-invite-test@example.invalid', repeat('a', 64), now() - interval '1 minute', 'pending'),
    (v_business_id, 'valid-invite-test@example.invalid', repeat('b', 64), now() + interval '1 day', 'pending');
END $$;

SET LOCAL ROLE anon;

DO $$
DECLARE
  v_result UUID;
BEGIN
  v_result := public.accept_portal_invitation(repeat('a', 64));
  IF v_result IS NOT NULL THEN
    RAISE EXCEPTION 'expired portal invitation was accepted';
  END IF;

  v_result := public.accept_portal_invitation(repeat('b', 64));
  IF v_result IS NULL THEN
    RAISE EXCEPTION 'valid portal invitation was not accepted';
  END IF;
END $$;

RESET ROLE;

DO $$
DECLARE
  v_expired_status TEXT;
  v_valid_status TEXT;
BEGIN
  SELECT status INTO v_expired_status
  FROM public.portal_invitations
  WHERE token = repeat('a', 64);

  SELECT status INTO v_valid_status
  FROM public.portal_invitations
  WHERE token = repeat('b', 64);

  IF v_expired_status IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'expired invitation status changed unexpectedly: %', v_expired_status;
  END IF;

  IF v_valid_status IS DISTINCT FROM 'accepted' THEN
    RAISE EXCEPTION 'valid invitation was not accepted: %', v_valid_status;
  END IF;
END $$;

ROLLBACK;
