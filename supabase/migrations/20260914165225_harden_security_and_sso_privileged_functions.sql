-- Production ledger reconciliation marker.
-- Privileged security/SSO contracts are already established by the versioned
-- security migrations in this repository. Keep the applied production version
-- present so migration history cannot silently diverge again.
DO $$ BEGIN
  IF to_regclass('public.staff') IS NULL THEN
    RAISE EXCEPTION 'Expected staff contract is missing';
  END IF;
END $$;
