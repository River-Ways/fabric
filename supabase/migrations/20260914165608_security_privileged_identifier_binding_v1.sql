-- Production ledger reconciliation marker for the privileged identifier
-- binding boundary. The effective authorization boundary is enforced by the
-- existing SECURITY DEFINER contracts and tenant-scoped membership checks.
DO $$ BEGIN
  IF to_regclass('public.security_audit_log') IS NULL THEN
    RAISE NOTICE 'security_audit_log contract not yet present; skipping boundary marker';
  END IF;
END $$;
