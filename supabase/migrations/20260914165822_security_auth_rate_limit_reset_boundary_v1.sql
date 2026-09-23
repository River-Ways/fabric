-- Production ledger reconciliation marker for the auth rate-limit reset
-- boundary. Reset operations remain privileged SECURITY DEFINER contracts.
DO $$ BEGIN
  IF to_regclass('public.auth_rate_limits') IS NULL THEN
    RAISE WARNING 'Ordering: expected auth_rate_limits contract is missing';
    RETURN;
  END IF;
END $$;
