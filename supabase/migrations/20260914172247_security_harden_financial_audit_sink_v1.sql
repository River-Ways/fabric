-- record_financial_audit is not defined anywhere in the migration chain. Guard
-- the privilege statements so a fresh chain does not fail; if the function is
-- ever introduced, this migration applies the intended lockdown to it.
DO $$ BEGIN
  IF to_regprocedure('public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) TO service_role;
  ELSE
    RAISE NOTICE 'record_financial_audit absent; audit sink lockdown skipped';
  END IF;
END $$;