-- Payment settlement is an explicit atomic service-role RPC boundary.
-- A status trigger must not call the settlement RPC because the RPC itself
-- transitions payment_transactions.status and can therefore re-enter settlement
-- and duplicate downstream accounting side effects.
-- This corrective migration removes the trigger/function whether or not the
-- preceding trigger migration has already been applied in an environment.

DROP TRIGGER IF EXISTS payment_transactions_atomic_settlement ON public.payment_transactions;
DROP FUNCTION IF EXISTS public.settle_payment_transaction_after_success();
