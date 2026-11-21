-- Regression for the caller-supplied SECURITY DEFINER overload exposed by replay.
DO $test$
DECLARE
  v_oid oid;
  v_definition text;
  v_security_definer boolean;
BEGIN
  SELECT p.oid, p.prosecdef, pg_get_functiondef(p.oid)
    INTO v_oid, v_security_definer, v_definition
  FROM pg_proc AS p
  JOIN pg_namespace AS n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'get_my_channels'
    AND pg_get_function_identity_arguments(p.oid) = 'p_user_id uuid';

  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'FAIL: public.get_my_channels(uuid) is missing';
  END IF;

  IF NOT v_security_definer THEN
    RAISE EXCEPTION 'FAIL: expected the compatibility RPC to remain SECURITY DEFINER';
  END IF;

  IF position('p_user_id is distinct from auth.uid()' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: caller-supplied user id is not bound to auth.uid()';
  END IF;

  IF position('public.get_current_staff()' IN lower(v_definition)) = 0
     OR position('active_staff.business_id = c.business_id' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: channel reads are not restricted to active business memberships';
  END IF;

  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute public.get_my_channels(uuid)';
  END IF;

  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated cannot execute public.get_my_channels(uuid)';
  END IF;
END
$test$;
