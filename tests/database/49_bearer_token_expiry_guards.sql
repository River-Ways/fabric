-- Verify bearer tokens are high entropy, expiring and protected by server-side checks.
BEGIN;

DO $test$
BEGIN
  IF NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.quotes'::regclass AND attname='access_token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.quotes'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.signature_requests'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.signature_signers'::regclass AND attname='signing_token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.invites'::regclass AND attname='token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_invitations'::regclass AND attname='token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_invitations'::regclass AND attname='expires_at' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_sessions'::regclass AND attname='token' AND NOT attisdropped)
     OR NOT (SELECT attnotnull FROM pg_attribute WHERE attrelid='public.portal_sessions'::regclass AND attname='expires_at' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'TEST FAIL: token or expiry column remains nullable';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='meeting_participants' AND column_name='guest_token_expires_at') THEN
    RAISE EXCEPTION 'TEST FAIL: meeting guest token expiry column missing';
  END IF;

  IF (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='quotes' AND column_name='access_token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='signature_signers' AND column_name='signing_token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_sessions' AND column_name='expires_at') IS NULL
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_invitations' AND column_name='expires_at') IS NULL
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_sessions' AND column_name='token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='portal_invitations' AND column_name='token') NOT LIKE '%gen_random_bytes(32)%'
     OR (SELECT column_default FROM information_schema.columns WHERE table_schema='public' AND table_name='invites' AND column_name='token') NOT LIKE '%gen_random_bytes(32)%' THEN
    RAISE EXCEPTION 'TEST FAIL: token entropy or expiry defaults are missing';
  END IF;

  IF has_function_privilege('anon','public.get_signature_request_by_token(text)','EXECUTE')
     OR has_function_privilege('authenticated','public.get_signature_request_by_token(text)','EXECUTE')
     OR has_function_privilege('anon','public.mark_signature_viewed(text)','EXECUTE')
     OR has_function_privilege('authenticated','public.mark_signature_viewed(text)','EXECUTE')
     OR has_function_privilege('anon','public.record_signature(text,text,inet,text)','EXECUTE')
     OR has_function_privilege('authenticated','public.record_signature(text,text,inet,text)','EXECUTE')
     OR has_function_privilege('anon','public.decline_signature(text)','EXECUTE')
     OR has_function_privilege('authenticated','public.decline_signature(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.get_signature_request_by_token(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.mark_signature_viewed(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.record_signature(text,text,inet,text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.decline_signature(text)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: signature bearer RPCs are not restricted to the broker service role';
  END IF;

  IF pg_get_functiondef('public.record_signature(text,text,inet,text)'::regprocedure) NOT LIKE '%length(v_url) > 350000%'
     OR pg_get_functiondef('public.record_signature(text,text,inet,text)'::regprocedure) NOT LIKE '%data:image/(png|jpeg|webp)%' THEN
    RAISE EXCEPTION 'TEST FAIL: signature image payload validation is missing';
  END IF;

  IF pg_get_functiondef('public.get_quote_by_token(text)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.respond_to_quote(text,boolean)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.accept_portal_invitation(text)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.verify_portal_session(text)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.accept_invite(text,text)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.accept_invite(text,text)'::regprocedure) NOT LIKE '%assert_aal2_if_mfa_enrolled%'
     OR pg_get_functiondef('public.get_invite_info(text)'::regprocedure) NOT LIKE '%^[0-9a-f]{64}$%'
     OR pg_get_functiondef('public.get_quote_by_token(text)'::regprocedure) LIKE '%expires_at IS NULL%'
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

  IF pg_get_functiondef('public.get_signature_request_by_token(text)'::regprocedure) NOT LIKE '%''sent''%'
     OR pg_get_functiondef('public.record_signature(text,text,inet,text)'::regprocedure) NOT LIKE '%''sent''%'
     OR pg_get_functiondef('public.decline_signature(text)'::regprocedure) NOT LIKE '%''sent''%'
     OR pg_get_functiondef('public.mark_signature_viewed(text)'::regprocedure) NOT LIKE '%''sent''%' THEN
    RAISE EXCEPTION 'TEST FAIL: sent signature requests are not supported by token endpoints';
  END IF;
END
$test$;

ROLLBACK;
