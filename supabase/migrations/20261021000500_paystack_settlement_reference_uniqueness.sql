-- PAY-007: database-enforced idempotency for Paystack settlement records.
-- Verified preflight on 2026-10-21: no duplicate Paystack provider references
-- in either table. Recheck before applying; keep this migration in draft.
-- This does not replace the outstanding atomic settlement RPC.

create unique index if not exists subscription_payments_paystack_reference_unique
  on public.subscription_payments (provider, provider_payment_id)
  where provider = 'paystack' and provider_payment_id is not null;

create unique index if not exists payments_paystack_reference_unique
  on public.payments (business_id, provider, provider_reference)
  where provider = 'paystack' and provider_reference is not null;
