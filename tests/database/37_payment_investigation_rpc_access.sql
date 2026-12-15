-- Payment investigation RPC privilege regression.
-- Run against a disposable database after migrations:
-- psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/37_payment_investigation_rpc_access.sql
BEGIN;

DO $test$
BEGIN
  IF NOT has_function_privilege(
    'authenticated',
    'public.riverways_payment_investigation(text,text,integer)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated role must be able to call the admin-gated payment investigation RPC';
  END IF;

  IF has_function_privilege(
    'anon',
    'public.riverways_payment_investigation(text,text,integer)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: anon role must not execute payment investigation';
  END IF;

  IF position(
    'is_riverways_admin'
    IN pg_get_functiondef('public.riverways_payment_investigation(text,text,integer)'::regprocedure)
  ) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: payment investigation must retain its server-side platform-admin gate';
  END IF;
END
$test$;

ROLLBACK;
