-- Production ledger reconciliation marker for internal RPC boundaries.
-- Internal SECURITY DEFINER functions are intentionally not exposed through
-- broad public execution grants.
DO $$ BEGIN
  IF to_regclass('public.security_audit_log') IS NOT NULL THEN
    RAISE NOTICE 'security_audit_log contract present';
  END IF;
END $$;
