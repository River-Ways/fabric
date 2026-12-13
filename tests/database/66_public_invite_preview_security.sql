-- The public invite preview is a narrow bearer-token lookup, not an acceptance path.
BEGIN;
DO $$
DECLARE
  v_preview OID := to_regprocedure('public.get_public_invite_preview(text)');
  v_accept OID := to_regprocedure('public.accept_invite(text,text)');
BEGIN
  IF v_preview IS NULL OR v_accept IS NULL THEN
    RAISE EXCEPTION 'public invite preview or authenticated acceptance function is missing';
  END IF;
  IF NOT has_function_privilege('anon', v_preview, 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous invite preview is not callable before signup';
  END IF;
  IF has_function_privilege('anon', v_accept, 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous users must not be able to accept invitations';
  END IF;
  IF NOT has_function_privilege('authenticated', v_accept, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated users must retain invite acceptance';
  END IF;
  IF (SELECT NOT prosecdef FROM pg_proc WHERE oid = v_preview) THEN
    RAISE EXCEPTION 'public invite preview must be SECURITY DEFINER to avoid broad table grants';
  END IF;
END
$$;
SET LOCAL ROLE anon;
DO $$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_public_invite_preview(repeat('0', 64));
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'unknown invitation token returned preview data';
  END IF;
  SELECT count(*) INTO v_count
  FROM public.get_public_invite_preview('short-token');
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'malformed invitation token returned preview data';
  END IF;
  BEGIN
    PERFORM 1 FROM public.accept_invite(repeat('0', 64), 'Anonymous User');
    RAISE EXCEPTION 'anonymous user unexpectedly accepted an invitation';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok - anonymous invitation acceptance is denied';
  END;
END
$$;
ROLLBACK;
