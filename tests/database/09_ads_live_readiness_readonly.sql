-- READ-ONLY Avenize pre-ads production database readiness probe.
-- Run only via an authorized read-only database session/SQL editor.
-- Never apply this file as a migration and never let a 'true' source test
-- substitute for a real provider checkout, backup restore and browser proof.
--
-- An absent RPC/migration should produce a false status, not an unhandled
-- privilege checker error. This query intentionally does not read customer rows.
with findings as (
 select
   to_regclass('public.platform_error_ingest_limits') is not null
     as platform_error_rate_limiter_exists,
   has_function_privilege(
     'authenticated',
     'public.log_platform_error(text,text,text,text,uuid,text,uuid)',
     'EXECUTE'
   ) as authenticated_error_ingest_enabled,
   not has_table_privilege(
     'authenticated','public.platform_error_events','INSERT'
   ) as platform_errors_direct_write_denied,
   to_regprocedure(
     'public.settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)'
   ) as settlement_fn,
   exists (
      select 1 from pg_indexes
      where schemaname = 'public' and
        indexname = 'subscription_payments_paystack_reference_unique'
   ) as subscription_reference_index_exists,
   exists (
      select 1 from pg_indexes
      where schemaname = 'public' and
        indexname = 'payments_paystack_reference_unique'
   ) as accounting_reference_index_exists,
   exists (
      select 1 from supabase_migrations.schema_migrations
      where version = '20261014152000'
   ) as platform_ingest_reconciliation_migrated,
   exists (
      select 1 from supabase_migrations.schema_migrations
      where version = '20261021001500'
   ) as atomic_settlement_migrated,
   exists (
      select 1 from supabase_migrations.schema_migrations
      where version = '20261021002500'
   ) as invoice_constraints_migrated
)
select
 platform_error_rate_limiter_exists,
 authenticated_error_ingest_enabled,
 platform_errors_direct_write_denied,
 settlement_fn is not null as atomic_settlement_rpc_exists,
 case when settlement_fn is null then false
      else has_function_privilege('service_role', settlement_fn, 'EXECUTE') end
     as settlement_service_role_allowed,
 case when settlement_fn is null then false
      else not has_function_privilege('anon', settlement_fn, 'EXECUTE')
           and not has_function_privilege('authenticated', settlement_fn, 'EXECUTE') end
     as settlement_browser_roles_denied,
 subscription_reference_index_exists,
 accounting_reference_index_exists,
 platform_ingest_reconciliation_migrated,
 atomic_settlement_migrated,
 invoice_constraints_migrated
from findings;
