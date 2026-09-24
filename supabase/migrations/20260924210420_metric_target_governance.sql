-- Metric target governance.
-- The live kpi_metrics contract has target_value but no target_date/created_at,
-- and metric_definitions has no category. Keep the migration aligned with the
-- production schema; the UI exposes target_date as nullable metadata.
create or replace function public.set_metric_target(
  p_metric_key text,
  p_target_value numeric,
  p_business_id uuid default null,
  p_target_date date default null
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
  v_business uuid; v_staff_id uuid; v_rows integer := 0; v_target_date date;
begin
  if p_metric_key is null or length(btrim(p_metric_key)) = 0 then
    raise exception using errcode='22023', message='METRIC_KEY_REQUIRED';
  end if;
  if p_target_value is null or p_target_value <= 0 then
    raise exception using errcode='22023', message='TARGET_MUST_BE_POSITIVE';
  end if;
  v_business := p_business_id;
  if v_business is null then
    select cs.business_id into v_business from public.get_current_staff() cs order by cs.id limit 1;
  end if;
  if v_business is null then raise exception using errcode='42501', message='NOT_PERMITTED'; end if;

  select s.id into v_staff_id
    from public.staff s
   where s.user_id=(select auth.uid())
     and s.business_id=v_business
     and s.role in ('owner','admin')
   limit 1;
  if v_staff_id is null then raise exception using errcode='42501', message='NOT_PERMITTED'; end if;
  if not exists (select 1 from public.metric_definitions d where d.key=p_metric_key) then
    raise exception using errcode='22023', message='UNKNOWN_METRIC';
  end if;

  v_target_date := coalesce(p_target_date,current_date);
  update public.kpi_metrics set target_value=p_target_value
   where business_id=v_business and metric_key=p_metric_key;
  get diagnostics v_rows=row_count;

  if v_rows=0 then
    insert into public.kpi_metrics(
      business_id,metric_key,current_value,target_value,period_start,period_end,data_source,source_detail
    )
    select v_business,d.key,null,p_target_value,
           date_trunc('month',current_date)::date,date_trunc('month',current_date)::date,
           d.sources::text,jsonb_build_object('target_only',true,'target_date',v_target_date)
      from public.metric_definitions d
     where d.key=p_metric_key;
    v_rows := 1;
  end if;

  return jsonb_build_object(
    'ok',true,'business_id',v_business,'metric_key',p_metric_key,
    'target_value',p_target_value,'target_date',v_target_date,'rows_updated',v_rows
  );
end;
$$;

create or replace function public.clear_metric_target(
  p_metric_key text,p_business_id uuid default null
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_business uuid; v_staff_id uuid; v_rows integer:=0;
begin
  if p_metric_key is null or length(btrim(p_metric_key))=0 then
    raise exception using errcode='22023',message='METRIC_KEY_REQUIRED';
  end if;
  v_business:=p_business_id;
  if v_business is null then
    select cs.business_id into v_business from public.get_current_staff() cs order by cs.id limit 1;
  end if;
  if v_business is null then raise exception using errcode='42501',message='NOT_PERMITTED'; end if;

  select s.id into v_staff_id
    from public.staff s
   where s.user_id=(select auth.uid())
     and s.business_id=v_business
     and s.role in ('owner','admin')
   limit 1;
  if v_staff_id is null then raise exception using errcode='42501',message='NOT_PERMITTED'; end if;

  update public.kpi_metrics set target_value=null
   where business_id=v_business and metric_key=p_metric_key;
  get diagnostics v_rows=row_count;
  return jsonb_build_object('ok',true,'business_id',v_business,'metric_key',p_metric_key,'rows_cleared',v_rows);
end;
$$;

create or replace function public.propagate_metric_target()
returns trigger
language plpgsql security definer set search_path=''
as $$
begin
  if new.target_value is null and new.metric_key is not null then
    select km.target_value into new.target_value
      from public.kpi_metrics km
     where km.business_id=new.business_id
       and km.metric_key=new.metric_key
       and km.target_value is not null
     order by km.period_end desc nulls last
     limit 1;
  end if;
  return new;
end;
$$;

drop trigger if exists propagate_metric_target_trg on public.kpi_metrics;
create trigger propagate_metric_target_trg
before insert on public.kpi_metrics
for each row execute function public.propagate_metric_target();

create or replace function public.list_metric_targets(p_business_id uuid default null)
returns table(
  metric_key text,label text,category text,unit text,dimension text,direction text,
  weight numeric,current_value numeric,target_value numeric,target_date date,
  period_end date,is_scored boolean
)
language sql security definer set search_path='' stable
as $$
with target_business as (
  select coalesce(
    p_business_id,
    (select cs.business_id from public.get_current_staff() cs order by cs.id limit 1)
  ) as business_id
)
select
  d.key,coalesce(hm.label,d.name),null::text,d.unit,hm.dimension,hm.direction,hm.weight,
  km.current_value,km.target_value,null::date,km.period_end,
  (km.current_value is not null and km.target_value is not null and km.target_value<>0)
from target_business tb
join public.metric_definitions d on true
left join public.health_metric_map hm on hm.metric_key=d.key
left join lateral(
  select k.current_value,k.target_value,k.period_end
    from public.kpi_metrics k
   where k.business_id=tb.business_id and k.metric_key=d.key
   order by k.period_end desc nulls last
   limit 1
) km on true
where tb.business_id is not null
  and exists(select 1 from public.get_current_staff() cs where cs.business_id=tb.business_id)
order by (case when hm.dimension is null then 1 else 0 end),hm.dimension,d.name;
$$;

revoke all on function public.set_metric_target(text,numeric,uuid,date) from public,anon;
revoke all on function public.clear_metric_target(text,uuid) from public,anon;
revoke all on function public.list_metric_targets(uuid) from public,anon;
grant execute on function public.set_metric_target(text,numeric,uuid,date) to authenticated;
grant execute on function public.clear_metric_target(text,uuid) to authenticated;
grant execute on function public.list_metric_targets(uuid) to authenticated;

comment on function public.set_metric_target(text,numeric,uuid,date) is
'Owner/admin target writer for governed business metrics. Targets are explicit and tenant-scoped.';
comment on function public.list_metric_targets(uuid) is
'Returns target state for governed metrics in the caller-accessible business.';
