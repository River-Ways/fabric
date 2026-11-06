-- READ-ONLY Paddle USD production readiness check.
-- This must run against production with PGOPTIONS default_transaction_read_only=on.
-- Never use a CI/shim schema to certify public payment processing.
with readiness as (
  select
    to_regprocedure('public.settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamptz,text,text,timestamptz)') as settlement,
    to_regprocedure('public.apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamptz,timestamptz,timestamptz)') as lifecycle,
    exists (select 1 from pg_indexes where schemaname='public'
      and indexname='subscription_payments_paddle_reference_unique') as receipt_index,
    exists (select 1 from pg_indexes where schemaname='public'
      and indexname='payments_paddle_reference_unique') as accounting_index,
    exists (select 1 from pg_constraint
      where conrelid='public.business_subscriptions'::regclass
        and conname='business_subscriptions_provider_check'
        and strpos(pg_get_constraintdef(oid),'paddle')>0) as provider_allowed,
    exists (select 1 from supabase_migrations.schema_migrations
      where version='20261021003500') as migrated
)
select
  settlement is not null as paddle_settlement_exists,
  case when settlement is null then false
    else has_function_privilege('service_role',settlement,'EXECUTE') end as role_allowed,
  case when settlement is null then false
    else not has_function_privilege('anon',settlement,'EXECUTE')
     and not has_function_privilege('authenticated',settlement,'EXECUTE') end as browser_denied,
  lifecycle is not null as lifecycle_exists,
  case when lifecycle is null then false
    else has_function_privilege('service_role',lifecycle,'EXECUTE') end as lifecycle_role_allowed,
  case when lifecycle is null then false
    else not has_function_privilege('anon',lifecycle,'EXECUTE')
     and not has_function_privilege('authenticated',lifecycle,'EXECUTE') end as lifecycle_browser_denied,
  receipt_index, accounting_index, provider_allowed, migrated
from readiness;
