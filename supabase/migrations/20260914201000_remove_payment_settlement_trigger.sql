-- The payment settlement trigger was an unsafe duplicate boundary: the
-- canonical settlement function already owns downstream side effects.
-- Remove the trigger/function so a successful ledger transition cannot cause
-- settlement to execute twice.

DROP TRIGGER IF EXISTS payment_transactions_atomic_settlement ON public.payment_transactions;
DROP FUNCTION IF EXISTS public.settle_payment_transaction_after_success();
