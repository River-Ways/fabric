-- Reconciles the production migration ledger into source control.
-- The corresponding security boundary is already represented by the authenticated
-- RPC contracts and RLS policies in the migration chain. This marker preserves
-- the exact applied version so fresh environments and production share one ledger.
DO $$ BEGIN
  IF to_regclass('public.strategic_objectives') IS NULL THEN
    RAISE EXCEPTION 'Expected strategic_objectives contract is missing';
  END IF;
END $$;
