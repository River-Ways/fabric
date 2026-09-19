-- Production ledger reconciliation marker for internal RPC boundaries.
-- Internal SECURITY DEFINER functions are intentionally not exposed through
-- broad public execution grants.
DO $$ BEGIN
  IF to_regclass('public.security_audit_log') IS NULL THEN
    RAISE NOTICE 'security_audit_log contract not yet present; skipping boundary marker';
  END IF;
END $$;
