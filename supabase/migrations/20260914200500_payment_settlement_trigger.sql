-- Make every server-side transition to payment_transactions.status=success
-- execute the same atomic downstream settlement boundary. This covers both
-- webhook and browser-return verification and makes a crash after the ledger
-- claim recoverable on the next verified attempt.

CREATE OR REPLACE FUNCTION public.settle_payment_transaction_after_success()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.status = 'success' AND OLD.status IS DISTINCT FROM NEW.status THEN
    PERFORM public.settle_payment_transaction(
      NEW.id,
      COALESCE(NEW.paid_at, NOW()),
      COALESCE(NEW.metadata, '{}'::jsonb)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS payment_transactions_atomic_settlement ON public.payment_transactions;
CREATE TRIGGER payment_transactions_atomic_settlement
AFTER UPDATE OF status ON public.payment_transactions
FOR EACH ROW
WHEN (NEW.status = 'success' AND OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION public.settle_payment_transaction_after_success();

REVOKE ALL ON FUNCTION public.settle_payment_transaction_after_success() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_payment_transaction_after_success() TO service_role;
