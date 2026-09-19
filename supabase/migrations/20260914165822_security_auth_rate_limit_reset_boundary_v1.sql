-- Production ledger reconciliation marker for the auth rate-limit reset
-- boundary. Reset operations remain privileged SECURITY DEFINER contracts.
DO $$ BEGIN
  IF to_regclass('public.auth_rate_limits') IS NULL THEN
    RAISE NOTICE 'auth_rate_limits contract not yet present; skipping boundary marker';
  END IF;
END $$;
