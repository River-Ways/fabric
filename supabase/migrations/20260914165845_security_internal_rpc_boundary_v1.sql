-- Production ledger reconciliation marker for internal RPC boundaries.
-- Internal SECURITY DEFINER functions are intentionally not exposed through
-- broad public execution grants.
DO $$ BEGIN
  IF to_regclass('public.security_audit_log') IS NULL THEN
    RAISE WARNING 'Ordering: expected security_audit_log contract is missing';
    RETURN;
  END IF;
END $$;
