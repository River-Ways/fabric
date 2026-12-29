-- Contract-level regression for the atomic approval decision boundary.
-- Runtime approval fixtures are covered separately; this test ensures the
-- production write boundary cannot regress to browser-supplied actor IDs or
-- split writes against the read-only approval_requests view.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_proc regprocedure := to_regprocedure('public.decide_approval(uuid,text,text)');
  v_definer boolean;
  v_definition text;
BEGIN
  IF v_proc IS NULL THEN
    RAISE EXCEPTION 'decide_approval(uuid,text,text) is missing';
  END IF;

  SELECT p.prosecdef, pg_get_functiondef(p.oid)
    INTO v_definer, v_definition
  FROM pg_proc p
  WHERE p.oid = v_proc;

  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'decide_approval must be SECURITY DEFINER';
  END IF;

  IF has_function_privilege('anon', v_proc, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute decide_approval';
  END IF;

  IF has_function_privilege('authenticated', v_proc, 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must execute decide_approval';
  END IF;

  FOREACH v_definition IN ARRAY ARRAY[
    'auth.uid()',
    'FOR UPDATE',
    'can_act_on_approval',
    'enforce_approval',
    'INSERT INTO public.approval_actions',
    'UPDATE public.approvals'
  ] LOOP
    IF position(lower(v_definition) IN lower(pg_get_functiondef(v_proc))) = 0 THEN
      RAISE EXCEPTION 'decide_approval is missing required contract: %', v_definition;
    END IF;
  END LOOP;

  IF position('p_approver_id' IN lower(pg_get_functiondef(v_proc))) > 0 THEN
    RAISE EXCEPTION 'decide_approval must resolve the actor from auth.uid(), not a browser-supplied approver ID';
  END IF;

  RAISE NOTICE 'PASS: atomic approval decision RPC contract and grants are present';
END
$$;
