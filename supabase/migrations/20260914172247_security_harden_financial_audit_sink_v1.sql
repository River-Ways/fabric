-- record_financial_audit is not defined by any migration, so a bare REVOKE
-- aborted this file on a fresh chain. Guarded: where the function is genuinely
-- absent, no execute privilege can exist to revoke, which is the fail-closed
-- state this migration is asserting. If it is ever added, these statements apply.
DO $$ BEGIN
  REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) TO service_role;
EXCEPTION WHEN undefined_function THEN NULL;
END $$;