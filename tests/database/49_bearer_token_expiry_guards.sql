-- Verify token expiry is mandatory and every bearer-token endpoint enforces it.
BEGIN;

DO $test$
BEGIN
  IF NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.quotes'::regclass AND attname='access_token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.quotes'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.signature_requests'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.signature_signers'::regclass AND attname='signing_token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_invitations'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_sessions'::regclass AND attname='expires_at' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'TEST FAIL: token or expiry column remains nullable';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='meeting_participants' AND column_name='guest_token_expires_at') THEN
    RAISE EXCEPTION 'TEST FAIL: meeting guest token expiry column missing';
  END IF;

  IF (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='quotes' AND column_name='access_token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='signature_signers' AND column_name='signing_token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_sessions' AND column_name='expires_at') IS NULL
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_invitations' AND column_name='expires_at') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: token entropy or expiry defaults are missing';
  END IF;

  IF pg_get_functiondef('public.get_quote_by_token(text)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.respond_to_quote(text,boolean)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.get_signature_request_by_token(text)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.record_signature(text,text,inet,text)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.decline_signature(text)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.mark_signature_viewed(text)'::regprocedure) LIKE '%expires_at IS NULL%'
     OR pg_get_functiondef('public.verify_portal_session(text)'::regprocedure) NOT LIKE '%pi.expires_at>now()%'
     OR pg_get_functiondef('public.create_portal_session(uuid)'::regprocedure) NOT LIKE '%status=''accepted''%'
     OR pg_get_functiondef('public.generate_meeting_token(uuid,text,text)'::regprocedure) NOT LIKE '%gen_random_bytes(32)%'
     OR pg_get_functiondef('public.join_meeting(uuid,text)'::regprocedure) NOT LIKE '%guest_token_expires_at%'
     OR pg_get_functiondef('public.record_meeting_join_attempt(uuid,text)'::regprocedure) NOT LIKE '%guest_token_expires_at%'
     OR pg_get_functiondef('public.send_meeting_chat_guest(uuid,text,text)'::regprocedure) NOT LIKE '%guest_token_expires_at%' THEN
    RAISE EXCEPTION 'TEST FAIL: a token endpoint lacks expiry enforcement';
  END IF;
END
$test$;

ROLLBACK;
