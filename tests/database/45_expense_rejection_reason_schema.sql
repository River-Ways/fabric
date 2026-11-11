-- Expense rejection reason schema contract.
BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'expense_claims'
       AND column_name = 'rejection_reason'
       AND data_type = 'text'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: expense_claims.rejection_reason text column is missing';
  END IF;
END $$;

ROLLBACK;
