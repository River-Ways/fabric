-- Harden the financial audit sink: service-role only, never PUBLIC/anon/authenticated.
--
-- Guarded by an existence check. `record_financial_audit` is not defined
-- anywhere in the committed migration chain, so an unguarded REVOKE aborts
-- this file with `function ... does not exist` and the hardening silently
-- never lands. When the function is genuinely absent there is nothing to
-- harden yet, so record that loudly instead of failing the chain — and the
-- hardening applies automatically once the function exists.
DO $$
BEGIN
  IF to_regprocedure('public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)') IS NULL THEN
    RAISE WARNING
      'record_financial_audit is not defined; skipping the audit-sink lockdown. '
      'Real gap: the financial audit sink is unprotected until it is created. '
      'See AVENIZE_IMPLEMENTATION_AUDIT.md.';
    RETURN;
  END IF;

  EXECUTE 'REVOKE EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) '
       || 'FROM PUBLIC, anon, authenticated';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb) '
       || 'TO service_role';
END $$;