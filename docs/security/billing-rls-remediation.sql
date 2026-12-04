-- REVIEW-ONLY REMEDIATION DRAFT.
-- Do not execute against production until approved and committed as a new,
-- CLI-generated Supabase migration. This file is documentation, not a migration.
--
-- Finding: current permissive SELECT policies expose subscription, invoice and
-- payment rows to every active staff member in the same business. UI route
-- guards do not protect direct PostgREST/Data API requests.
--
-- Authorization source: public.get_current_staff() returns the authenticated
-- user's active staff membership (auth.uid()-scoped, SECURITY DEFINER, fixed
-- search_path). Only active owner/admin memberships may read billing administration records. EXISTS is used so users with multiple business memberships are checked against the row's exact business_id; no arbitrary LIMIT 1 selection occurs.

begin;

drop policy if exists "Staff can read own business subscriptions" on public.business_subscriptions;
drop policy if exists "business_subscriptions_select" on public.business_subscriptions;
create policy "Billing admins can read business subscriptions"
  on public.business_subscriptions
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.get_current_staff() as current_staff
      where current_staff.business_id = business_subscriptions.business_id
        and lower(coalesce(current_staff.role, '')) in ('owner', 'admin')
    )
  );

drop policy if exists "Staff can read own invoices" on public.subscription_invoices;
drop policy if exists "subscription_invoices_select" on public.subscription_invoices;
create policy "Billing admins can read subscription invoices"
  on public.subscription_invoices
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.get_current_staff() as current_staff
      where current_staff.business_id = subscription_invoices.business_id
        and lower(coalesce(current_staff.role, '')) in ('owner', 'admin')
    )
  );

drop policy if exists "Staff can read own subscription payments" on public.subscription_payments;
drop policy if exists "subscription_payments_select" on public.subscription_payments;
create policy "Billing admins can read subscription payments"
  on public.subscription_payments
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.get_current_staff() as current_staff
      where current_staff.business_id = subscription_payments.business_id
        and lower(coalesce(current_staff.role, '')) in ('owner', 'admin')
    )
  );

commit;

-- Post-application inspection (must return exactly the three Billing admins
-- SELECT policies above, plus any intentionally retained service-role policies).
select schemaname, tablename, policyname, roles, cmd, qual
from pg_policies
where schemaname = 'public'
  and tablename in (
    'business_subscriptions',
    'subscription_invoices',
    'subscription_payments'
  )
order by tablename, policyname;
