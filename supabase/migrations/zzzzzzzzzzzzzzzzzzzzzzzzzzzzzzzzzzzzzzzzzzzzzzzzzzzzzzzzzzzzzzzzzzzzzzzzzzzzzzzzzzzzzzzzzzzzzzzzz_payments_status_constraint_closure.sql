-- Establish the canonical accounting-payment status vocabulary before final provider closure.
-- The legacy payments table was created before its later status column was added;
-- the original CREATE TABLE IF NOT EXISTS in 040 therefore did not install this CHECK.
-- NOT VALID keeps the migration explicit and VALIDATE fails closed if existing rows
-- contain an undocumented status; no historical values are rewritten.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.payments'::regclass
      AND conname = 'payments_status_check'
  ) THEN
    ALTER TABLE public.payments
      ADD CONSTRAINT payments_status_check
      CHECK (status IN ('pending', 'processing', 'successful', 'failed', 'refunded', 'partially_refunded', 'cancelled'))
      NOT VALID;
  END IF;
END $$;

ALTER TABLE public.payments
  VALIDATE CONSTRAINT payments_status_check;
