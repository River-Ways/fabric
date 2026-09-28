-- Organization-level consolidated reporting.
-- Returns currency-scoped rows rather than falsely summing unlike currencies.
create or replace function public.get_organization_consolidated_metrics(
  p_organization_id uuid,
  p_days integer default 90
)
returns table(
  business_id uuid,
  business_name text,
  entity_type text,
  parent_business_id uuid,
  currency_code text,
  paid_revenue numeric,
  cash_income numeric,
  cash_expense numeric,
  net_cash numeric,
  open_pipeline numeric,
  won_pipeline numeric,
  overdue_invoice_balance numeric
)
language sql
security definer
stable
set search_path = public, pg_temp
as $function$
  with authorized as (
    select 1 from public.organization_memberships om
    where om.organization_id = p_organization_id
      and om.user_id = auth.uid() and om.is_active
      and om.role in ('group_owner','group_admin')
    limit 1
  ),
  scope as (
    select b.id, b.name, b.entity_type, b.parent_business_id,
           coalesce(nullif(b.base_currency,''), nullif(o.default_currency_code,''), 'NGN') as currency_code
    from public.businesses b
    join public.organizations o on o.id = b.organization_id
    where b.organization_id = p_organization_id
      and exists (select 1 from authorized)
  )
  select s.id, s.name, s.entity_type, s.parent_business_id, s.currency_code,
         coalesce((select sum(i.total) from public.invoices i where i.business_id=s.id and lower(coalesce(i.status,''))='paid' and i.created_at >= now() - make_interval(days => greatest(1, least(coalesce(p_days,90),3650)))),0),
         coalesce((select sum(c.amount) from public.cashflow_entries c where c.business_id=s.id and lower(coalesce(c.type,''))='income' and c.date >= current_date - greatest(1, least(coalesce(p_days,90),3650))),0),
         coalesce((select sum(c.amount) from public.cashflow_entries c where c.business_id=s.id and lower(coalesce(c.type,''))='expense' and c.date >= current_date - greatest(1, least(coalesce(p_days,90),3650))),0),
         coalesce((select sum(case when lower(coalesce(c.type,''))='income' then c.amount else -c.amount end) from public.cashflow_entries c where c.business_id=s.id and c.date >= current_date - greatest(1, least(coalesce(p_days,90),3650))),0),
         coalesce((select sum(d.value) from public.deals d where d.business_id=s.id and lower(coalesce(d.stage,'')) not in ('won','closed_won','closed-won','lost','closed_lost','closed-lost')),0),
         coalesce((select sum(d.value) from public.deals d where d.business_id=s.id and lower(coalesce(d.stage,'')) in ('won','closed_won','closed-won')),0),
         coalesce((select sum(greatest(coalesce(i.balance,0),0)) from public.invoices i where i.business_id=s.id and coalesce(i.balance,0)>0 and i.due_date < current_date and lower(coalesce(i.status,'')) not in ('paid','cancelled','canceled')),0)
  from scope s
  order by s.parent_business_id nulls first, s.name;
$function$;

revoke all on function public.get_organization_consolidated_metrics(uuid,integer) from public, anon;
grant execute on function public.get_organization_consolidated_metrics(uuid,integer) to authenticated;

comment on function public.get_organization_consolidated_metrics(uuid,integer) is
  'Owner/admin consolidated operating and financial metrics by business. Never sums across currencies; returns currency-scoped rows.';
