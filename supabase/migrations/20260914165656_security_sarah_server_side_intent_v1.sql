-- Production ledger reconciliation marker for Sarah server-side intent
-- authorization. Runtime Sarah execution is fail-closed and uses the bounded
-- action-run approval contracts already present in the migration chain.
DO $$ BEGIN
  IF to_regclass('public.sarah_action_runs') IS NULL THEN
    RAISE EXCEPTION 'Expected sarah_action_runs contract is missing';
  END IF;
END $$;
