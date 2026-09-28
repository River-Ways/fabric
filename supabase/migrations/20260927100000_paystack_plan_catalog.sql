-- Paystack plan catalog + provider subscription lifecycle
create table if not exists public.paystack_plan_mappings (
  id uuid primary key default gen_random_uuid(),
  plan_code text not null,
  billing_cycle text not null check (billing_cycle in ('monthly','yearly')),
  currency text not null check (currency in ('NGN','USD')),
  paystack_plan_code text not null unique,
  amount_cents bigint not null check (amount_cents > 0),
  paystack_interval text not null check (paystack_interval in ('monthly','annually')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(plan_code,billing_cycle,currency)
);
alter table public.paystack_plan_mappings enable row level security;
revoke all on public.paystack_plan_mappings from public, anon, authenticated;

alter table public.business_subscriptions
  add column if not exists provider_subscription_code text,
  add column if not exists provider_subscription_token text,
  add column if not exists provider_plan_code text;

create index if not exists idx_paystack_plan_mappings_lookup
  on public.paystack_plan_mappings(plan_code,billing_cycle,currency);
create index if not exists idx_business_subscriptions_provider_subscription
  on public.business_subscriptions(provider_subscription_code);
