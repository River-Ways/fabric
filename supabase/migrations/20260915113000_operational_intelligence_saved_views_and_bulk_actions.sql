create table if not exists public.operational_intelligence_saved_views (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 100),
  desk text not null check (desk in ('port','coi','churn')),
  filters jsonb not null default '{}'::jsonb,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id,user_id,name)
);
create index if not exists idx_oi_saved_views_user on public.operational_intelligence_saved_views (business_id,user_id,desk,updated_at desc);
alter table public.operational_intelligence_saved_views enable row level security;
alter table public.operational_intelligence_saved_views force row level security;
drop policy if exists oi_saved_views_select on public.operational_intelligence_saved_views;
create policy oi_saved_views_select on public.operational_intelligence_saved_views for select to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_insert on public.operational_intelligence_saved_views;
create policy oi_saved_views_insert on public.operational_intelligence_saved_views for insert to authenticated with check (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_update on public.operational_intelligence_saved_views;
create policy oi_saved_views_update on public.operational_intelligence_saved_views for update to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid()) with check (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_delete on public.operational_intelligence_saved_views;
create policy oi_saved_views_delete on public.operational_intelligence_saved_views for delete to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
grant select,insert,update,delete on public.operational_intelligence_saved_views to authenticated;

create or replace function public.bulk_transition_operational_intelligence_cases(
  p_case_ids uuid[],
  p_status text default null,
  p_owner_user_id uuid default null,
  p_note text default null
)
returns integer
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare v_id uuid; v_count integer := 0; v_business uuid := (select business_id from public.get_current_staff());
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_status is not null and p_status not in ('open','acknowledged','in_progress','resolved','dismissed') then raise exception 'Invalid case status'; end if;
  if p_owner_user_id is not null and not exists (select 1 from public.staff s where s.business_id=v_business and s.user_id=p_owner_user_id) then raise exception 'Owner must belong to the active business'; end if;
  foreach v_id in array coalesce(p_case_ids,'{}'::uuid[]) loop
    if exists (select 1 from public.operational_intelligence_cases c where c.id=v_id and c.business_id=v_business) then
      perform public.transition_operational_intelligence_case(v_id,p_status,p_owner_user_id,null,null,null,null,null,p_note);
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;
grant execute on function public.bulk_transition_operational_intelligence_cases(uuid[],text,uuid,text) to authenticated;
