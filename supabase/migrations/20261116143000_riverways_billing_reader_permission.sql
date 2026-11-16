-- Billing summaries expose subscription and customer business metadata.
-- Restrict the reader to finance operators rather than the legacy console gate.
create or replace function public.riverways_billing_activity()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_plans jsonb; v_status jsonb; v_recent jsonb;
begin
  if not public.has_riverways_permission('finance.operations') then return jsonb_build_object('authorized',false); end if;
  if to_regclass('public.business_subscriptions') is not null then
    execute 'select coalesce(jsonb_object_agg(plan,n),''{}''::jsonb) from (select plan,count(*) n from public.business_subscriptions group by plan) t'
      into v_plans;
    execute 'select coalesce(jsonb_object_agg(status,n),''{}''::jsonb) from (select status,count(*) n from public.business_subscriptions group by status) t'
      into v_status;
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select b.name as business, s.plan, s.status, s.updated_at from public.business_subscriptions s join public.businesses b on b.id = s.business_id order by s.updated_at desc limit 25) t'
      into v_recent;
  else
    v_plans := '{}'::jsonb; v_status := '{}'::jsonb; v_recent := '[]'::jsonb;
  end if;
  return jsonb_build_object('authorized',true,'by_plan',v_plans,'by_status',v_status,'recent',v_recent);
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_billing_activity() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_billing_activity() TO authenticated, service_role;
