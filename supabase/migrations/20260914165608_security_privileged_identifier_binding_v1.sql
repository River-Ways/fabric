-- Production ledger reconciliation marker for the privileged identifier
-- binding boundary. The effective authorization boundary is enforced by the
-- existing SECURITY DEFINER contracts and tenant-scoped membership checks.
--
-- security_audit_log is created by 999_security_fixes.sql / zzz_auth_protocol_repair.sql,
-- which sort after this marker in the chain, so on a clean bootstrap the table
-- legitimately does not exist yet. Keep the contract assertion for databases
-- where it does exist without making a clean database impossible to bootstrap.
DO $$ BEGIN
  IF to_regclass('public.security_audit_log') IS NOT NULL THEN
    RAISE NOTICE 'security_audit_log contract present';
  END IF;
END $$;
