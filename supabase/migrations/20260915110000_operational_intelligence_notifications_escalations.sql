-- Operational Intelligence standalone depth: persistent saved views,
-- deterministic escalation rules and notification delivery records.

create table if not exists public.operational_intelligence_saved_views (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  desk text not null check (desk in ('port','coi','churn')),
  name text not null,
  filters jsonb not null default '{}'::jsonb,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id, user_id, desk, name)
);

create table if not exists public.operational_intelligence_escalation_rules (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  desk text not null check (desk in ('port','coi','churn')),
  severity text not null check (severity in ('low','medium','high','critical')),
  delay_minutes integer not null check (delay_minutes >= 0),
  notify_owner boolean not null default true,
  notify_managers boolean not null default true,
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id, desk, severity)
);

create table if not exists public.operational_intelligence_escalations (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  case_id uuid not null references public.operational_intelligence_cases(id) on delete cascade,
  rule_id uuid not null references public.operational_intelligence_escalation_rules(id) on delete cascade,
  escalation_level integer not null default 1 check (escalation_level > 0),
  owner_notified boolean not null default false,
  managers_notified boolean not null default false,
  created_at timestamptz not null default now(),
  unique (case_id, rule_id, escalation_level)
);

create index if not exists idx_oi_saved_views_user_desk on public.operational_intelligence_saved_views (business_id, user_id, desk, updated_at desc);
create index if not exists idx_oi_escalation_rules_business on public.operational_intelligence_escalation_rules (business_id, desk, severity) where enabled;
create index if not exists idx_oi_escalations_case on public.operational_intelligence_escalations (case_id, created_at desc);

alter table public.operational_intelligence_saved_views enable row level security;
alter table public.operational_intelligence_saved_views force row level security;
alter table public.operational_intelligence_escalation_rules enable row level security;
alter table public.operational_intelligence_escalation_rules force row level security;
alter table public.operational_intelligence_escalations enable row level security;
alter table public.operational_intelligence_escalations force row level security;

drop policy if exists oi_saved_views_select on public.operational_intelligence_saved_views;
create policy oi_saved_views_select on public.operational_intelligence_saved_views for select to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_insert on public.operational_intelligence_saved_views;
create policy oi_saved_views_insert on public.operational_intelligence_saved_views for insert to authenticated with check (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_update on public.operational_intelligence_saved_views;
create policy oi_saved_views_update on public.operational_intelligence_saved_views for update to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid()) with check (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());
drop policy if exists oi_saved_views_delete on public.operational_intelligence_saved_views;
create policy oi_saved_views_delete on public.operational_intelligence_saved_views for delete to authenticated using (business_id = (select business_id from public.get_current_staff()) and user_id = auth.uid());

drop policy if exists oi_escalation_rules_select on public.operational_intelligence_escalation_rules;
create policy oi_escalation_rules_select on public.operational_intelligence_escalation_rules for select to authenticated using (business_id = (select business_id from public.get_current_staff()));
drop policy if exists oi_escalation_rules_manage on public.operational_intelligence_escalation_rules;
create policy oi_escalation_rules_manage on public.operational_intelligence_escalation_rules for all to authenticated using (business_id = (select business_id from public.get_current_staff())) with check (business_id = (select business_id from public.get_current_staff()));

drop policy if exists oi_escalations_select on public.operational_intelligence_escalations;
create policy oi_escalations_select on public.operational_intelligence_escalations for select to authenticated using (business_id = (select business_id from public.get_current_staff()));

grant select, insert, update, delete on public.operational_intelligence_saved_views to authenticated;
grant select, insert, update, delete on public.operational_intelligence_escalation_rules to authenticated;
grant select on public.operational_intelligence_escalations to authenticated;

create or replace function public.save_operational_intelligence_view(
  p_desk text,
  p_name text,
  p_filters jsonb,
  p_is_default boolean default false
)
returns public.operational_intelligence_saved_views
language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_row public.operational_intelligence_saved_views;
 v_business_id uuid := (select business_id from public.get_current_staff());
begin
  if p_desk not in ('port','coi','churn') then raise exception 'Invalid desk'; end if;
  if nullif(trim(p_name), '') is null then raise exception 'View name is required'; end if;
  if p_is_default then
    update public.operational_intelligence_saved_views set is_default = false where business_id = v_business_id and user_id = auth.uid() and desk = p_desk;
  end if;
  insert into public.operational_intelligence_saved_views (business_id,user_id,desk,name,filters,is_default)
  values (v_business_id,auth.uid(),p_desk,trim(p_name),coalesce(p_filters,'{}'::jsonb),p_is_default)
  on conflict (business_id,user_id,desk,name) do update set filters=excluded.filters,is_default=excluded.is_default,updated_at=now()
  returning * into v_row;
  return v_row;
end;
$$;

grant execute on function public.save_operational_intelligence_view(text,text,jsonb,boolean) to authenticated;

create or replace function public.run_operational_intelligence_escalations()
returns integer
language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  v_count integer := 0;
  v_case record;
  v_rule record;
  v_escalation_id uuid;
  v_target uuid;
  v_owner_notified boolean;
  v_manager_notified boolean;
begin
  for v_case in
    select c.* from public.operational_intelligence_cases c
    where c.status in ('open','acknowledged','in_progress')
      and (c.due_at is null or c.due_at <= now())
  loop
    select r.* into v_rule
    from public.operational_intelligence_escalation_rules r
    where r.business_id = v_case.business_id
      and r.desk = v_case.desk
      and r.severity = v_case.severity
      and r.enabled = true
      and v_case.created_at + make_interval(mins => r.delay_minutes) <= now()
    limit 1;
    if not found then continue; end if;

    insert into public.operational_intelligence_escalations (business_id,case_id,rule_id,escalation_level)
    values (v_case.business_id,v_case.id,v_rule.id,1)
    on conflict (case_id,rule_id,escalation_level) do nothing
    returning id into v_escalation_id;
    if v_escalation_id is null then continue; end if;

    v_owner_notified := false;
    v_manager_notified := false;
    if v_rule.notify_owner and v_case.owner_user_id is not null then
      perform public.create_notification(
        v_case.owner_user_id, v_case.business_id,
        'Operational intelligence escalation',
        v_case.title || ' requires attention.',
        'reminder'::notification_category, 'in_app'::notification_channel,
        'operational_intelligence_case', v_case.id,
        jsonb_build_object('desk',v_case.desk,'severity',v_case.severity,'escalation_id',v_escalation_id),
        '/app/intelligence/desks', 'Open desk'
      );
      v_owner_notified := true;
    end if;

    if v_rule.notify_managers then
      for v_target in
        select s.user_id from public.staff s
        where s.business_id = v_case.business_id
          and coalesce(s.role,'') in ('owner','admin','manager')
          and s.user_id is distinct from v_case.owner_user_id
      loop
        perform public.create_notification(
          v_target, v_case.business_id,
          'Operational intelligence escalation',
          v_case.title || ' is overdue and needs management attention.',
          'reminder'::notification_category, 'in_app'::notification_channel,
          'operational_intelligence_case', v_case.id,
          jsonb_build_object('desk',v_case.desk,'severity',v_case.severity,'escalation_id',v_escalation_id),
          '/app/intelligence/desks', 'Open desk'
        );
        v_manager_notified := true;
      end loop;
    end if;

    update public.operational_intelligence_escalations
    set owner_notified=v_owner_notified, managers_notified=v_manager_notified
    where id=v_escalation_id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

grant execute on function public.run_operational_intelligence_escalations() to authenticated;

insert into public.operational_intelligence_escalation_rules (business_id,desk,severity,delay_minutes)
select b.id, d.desk, s.severity,
  case s.severity when 'critical' then 0 when 'high' then 60 when 'medium' then 240 else 1440 end
from public.businesses b
cross join (values ('port'),('coi'),('churn')) d(desk)
cross join (values ('low'),('medium'),('high'),('critical')) s(severity)
on conflict (business_id,desk,severity) do nothing;
