-- Payment/subscription hot-path FK indexes.
-- These support tenant-scoped reads, webhook reconciliation and entitlement joins.
create index if not exists idx_business_entitlements_business_id
  on public.business_entitlements (business_id);
create index if not exists idx_business_subscriptions_business_id
  on public.business_subscriptions (business_id);
create index if not exists idx_payment_transactions_business_id
  on public.payment_transactions (business_id);
create index if not exists idx_subscription_provider_attempts_business_id
  on public.subscription_provider_attempts (business_id);
