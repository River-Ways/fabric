-- Production ledger reconciliation marker for cross-entity reference
-- binding. Resource mutations must remain tenant-scoped and validated by the
-- authenticated data boundary.
DO $$ BEGIN
  IF to_regclass('public.deals') IS NULL THEN
    RAISE EXCEPTION 'Expected deals contract is missing';
  END IF;
END $$;
