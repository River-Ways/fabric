-- Account-deletion lifecycle safety and recovery regression.
BEGIN;

DO $test$
DECLARE
  claim_source text;
  finalize_source text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'account_deletion_requests'
      AND column_name = 'processing_started_at'
      AND data_type = 'timestamp with time zone'
  ) THEN
    RAISE EXCEPTION 'processing_started_at lease column is missing';
  END IF;

  SELECT pg_get_functiondef('public.claim_account_deletion_requests(integer)'::regprocedure)
    INTO claim_source;
  SELECT pg_get_functiondef('public.finalize_account_deletion(uuid,boolean,text)'::regprocedure)
    INTO finalize_source;

  IF position('auth.jwt()' IN claim_source) = 0
     OR position('service_role' IN claim_source) = 0 THEN
    RAISE EXCEPTION 'claim RPC must authorize using the service-role JWT claim';
  END IF;
  IF position('15 minutes' IN claim_source) = 0
     OR position('processing_started_at' IN claim_source) = 0 THEN
    RAISE EXCEPTION 'claim RPC must recover stale in_review leases';
  END IF;
  IF position('successor' IN claim_source) = 0
     OR position('successor.role' IN claim_source) = 0 THEN
    RAISE EXCEPTION 'claim RPC must require another active owner/admin';
  END IF;
  IF position('auth.jwt()' IN finalize_source) = 0
     OR position('processing_started_at = NULL' IN finalize_source) = 0 THEN
    RAISE EXCEPTION 'finalize RPC must authorize and clear processing lease';
  END IF;
END;
$test$;

ROLLBACK;
