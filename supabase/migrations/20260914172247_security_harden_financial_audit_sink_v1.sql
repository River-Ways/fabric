-- record_financial_audit is a production-database financial audit sink; it is
-- not created by this migration chain. Apply the grants only when it exists so
-- a clean bootstrap remains reproducible.
DO $$ BEGIN
  IF to_regprocedure('public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)') IS NOT NULL THEN
    REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) TO service_role;
  END IF;
END $$;