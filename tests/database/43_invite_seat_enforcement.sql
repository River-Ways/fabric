-- Regression contract: invitation acceptance must enforce the plan seat
-- limit inside the SECURITY DEFINER function, not only in the client.
DO $$
DECLARE
  v_function_oid OID;
  v_definition TEXT;
  v_config TEXT;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'invites'
      AND column_name = 'used_at'
  ) THEN
    RAISE EXCEPTION 'public.invites.used_at is required for successful invite redemption';
  END IF;

  v_function_oid := to_regprocedure('public.accept_invite(text,text)');
  IF v_function_oid IS NULL THEN
    RAISE EXCEPTION 'public.accept_invite(text,text) is missing';
  END IF;

  SELECT pg_get_functiondef(v_function_oid) INTO v_definition;
  IF position('can_add_team_member' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'accept_invite does not enforce the server-side seat limit';
  END IF;
  IF position('for update' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'accept_invite does not lock the invite against concurrent acceptance';
  END IF;
  IF position('security definer' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'accept_invite must remain SECURITY DEFINER';
  END IF;

  SELECT array_to_string(p.proconfig, ',')
  INTO v_config
  FROM pg_proc p
  WHERE p.oid = v_function_oid;

  IF v_config IS NULL OR v_config NOT LIKE '%search_path=public, extensions, auth, storage, pg_temp%' THEN
    RAISE EXCEPTION 'accept_invite must keep its fixed, safe search_path; got %', v_config;
  END IF;

  IF has_function_privilege('anon', v_function_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute accept_invite';
  END IF;
  IF NOT has_function_privilege('authenticated', v_function_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must retain accept_invite execution';
  END IF;
END
$$;
