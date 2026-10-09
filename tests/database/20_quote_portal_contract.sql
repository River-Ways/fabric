-- Quote portal contract regression: no private row data and matching RPC signatures.
DO $$
DECLARE
  get_oid REGPROCEDURE := to_regprocedure('public.get_quote_by_token(text)');
  respond_oid REGPROCEDURE := to_regprocedure('public.respond_to_quote(text,boolean)');
  old_respond_oid REGPROCEDURE := to_regprocedure('public.respond_to_quote(text,text)');
  result_type OID;
  function_source TEXT;
  projection JSONB;
BEGIN
  IF get_oid IS NULL OR respond_oid IS NULL THEN
    RAISE EXCEPTION 'FAIL: public quote portal RPC contract is incomplete';
  END IF;
  IF old_respond_oid IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: obsolete respond_to_quote(text,text) signature remains';
  END IF;

  SELECT p.prorettype INTO result_type FROM pg_proc p WHERE p.oid = get_oid;
  IF result_type <> 'jsonb'::regtype THEN
    RAISE EXCEPTION 'FAIL: get_quote_by_token must return JSONB, not a full quotes composite';
  END IF;
  SELECT pg_get_functiondef(get_oid) INTO function_source;
  IF position('client_email' IN lower(function_source)) > 0
     OR position('client_address' IN lower(function_source)) > 0
     OR position('access_token' IN lower(function_source)) > 0
     OR position('return q' IN lower(function_source)) > 0
     OR position('select q.*' IN lower(function_source)) > 0 THEN
    RAISE EXCEPTION 'FAIL: public quote function appears to expose private quote row fields';
  END IF;

  IF NOT has_function_privilege('anon', get_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', get_oid, 'EXECUTE')
     OR NOT has_function_privilege('anon', respond_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', respond_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: public token-scoped quote portal grants are missing';
  END IF;

  IF public.get_quote_by_token('short') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: short quote token must be rejected';
  END IF;
  IF public.respond_to_quote('short', TRUE) IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: invalid quote token must not mutate a quote';
  END IF;

  RAISE NOTICE 'PASS: public quote portal returns least data and frontend-compatible RPC signatures';
END;
$$;
