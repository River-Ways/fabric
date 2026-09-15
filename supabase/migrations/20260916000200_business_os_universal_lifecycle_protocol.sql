-- Universal open/start -> active -> pause/break -> resume -> close protocol.
-- Attaches to canonical business entities without replacing their domain records.

create table if not exists public.business_activity_lifecycles (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  actor_staff_id uuid references public.staff(id) on delete set null,
  entity_type text not null,
  entity_id uuid,
  lifecycle_type text not null,
  state text not null check (state in ('open','active','paused','closed','cancelled')),
  started_at timestamptz not null default now(),
  closed_at timestamptz,
  timezone text,
  evidence jsonb not null default '{}'::jsonb,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((state in ('closed','cancelled')) = (closed_at is not null))
);

create table if not exists public.business_activity_intervals (
  id uuid primary key default gen_random_uuid(),
  lifecycle_id uuid not null references public.business_activity_lifecycles(id) on delete cascade,
  interval_type text not null check (interval_type in ('active','break','pause')),
  started_at timestamptz not null,
  ended_at timestamptz,
  reason text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (ended_at is null or ended_at >= started_at)
);

alter table public.business_activity_lifecycles enable row level security;
alter table public.business_activity_intervals enable row level security;

create policy "business activity lifecycles accessible to members" on public.business_activity_lifecycles for all to authenticated
using (exists (select 1 from public.staff s where s.business_id=business_activity_lifecycles.business_id and s.user_id=(select auth.uid()) and coalesce(s.is_active,s.active,true)))
with check (exists (select 1 from public.staff s where s.business_id=business_activity_lifecycles.business_id and s.user_id=(select auth.uid()) and coalesce(s.is_active,s.active,true)));

create policy "business activity intervals accessible to lifecycle members" on public.business_activity_intervals for all to authenticated
using (exists (select 1 from public.business_activity_lifecycles l join public.staff s on s.business_id=l.business_id where l.id=business_activity_intervals.lifecycle_id and s.user_id=(select auth.uid()) and coalesce(s.is_active,s.active,true)))
with check (exists (select 1 from public.business_activity_lifecycles l join public.staff s on s.business_id=l.business_id where l.id=business_activity_intervals.lifecycle_id and s.user_id=(select auth.uid()) and coalesce(s.is_active,s.active,true)));

grant select,insert,update,delete on public.business_activity_lifecycles to authenticated;
grant select,insert,update,delete on public.business_activity_intervals to authenticated;

create index if not exists idx_activity_lifecycle_business_state on public.business_activity_lifecycles(business_id,state);
create index if not exists idx_activity_lifecycle_entity on public.business_activity_lifecycles(entity_type,entity_id);
create index if not exists idx_activity_lifecycle_actor on public.business_activity_lifecycles(actor_staff_id,started_at desc);
create index if not exists idx_activity_interval_lifecycle on public.business_activity_intervals(lifecycle_id,started_at);

create or replace function public.open_business_activity(p_business_id uuid,p_entity_type text,p_entity_id uuid,p_lifecycle_type text,p_metadata jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path=public,extensions,pg_temp as $$
declare v_user uuid:=auth.uid(); v_staff uuid; v_id uuid; v_tz text; begin
  if v_user is null then raise exception 'Authentication required'; end if;
  select s.id into v_staff from public.staff s where s.business_id=p_business_id and s.user_id=v_user and coalesce(s.is_active,s.active,true) limit 1;
  if v_staff is null then raise exception 'Business access denied'; end if;
  select timezone into v_tz from public.businesses where id=p_business_id;
  if exists (select 1 from public.business_activity_lifecycles where business_id=p_business_id and actor_staff_id=v_staff and lifecycle_type=p_lifecycle_type and state in ('open','active','paused')) then raise exception 'An open lifecycle already exists for this activity type'; end if;
  insert into public.business_activity_lifecycles(business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,timezone,metadata) values(p_business_id,v_staff,lower(trim(p_entity_type)),p_entity_id,lower(trim(p_lifecycle_type)),'active',v_tz,coalesce(p_metadata,'{}'::jsonb)) returning id into v_id;
  insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(v_id,'active',now()); return v_id;
end; $$;

create or replace function public.pause_business_activity(p_lifecycle_id uuid,p_reason text default null)
returns uuid language plpgsql security definer set search_path=public,extensions,pg_temp as $$
declare v_user uuid:=auth.uid(); v_id uuid; begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not exists (select 1 from public.business_activity_lifecycles l join public.staff s on s.business_id=l.business_id where l.id=p_lifecycle_id and s.user_id=v_user and coalesce(s.is_active,s.active,true) and l.state in ('active','open')) then raise exception 'Lifecycle access or state invalid'; end if;
  update public.business_activity_intervals set ended_at=now() where lifecycle_id=p_lifecycle_id and interval_type='active' and ended_at is null;
  update public.business_activity_lifecycles set state='paused',updated_at=now() where id=p_lifecycle_id returning id into v_id;
  insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at,reason) values(p_lifecycle_id,'break',now(),p_reason); return v_id;
end; $$;

create or replace function public.resume_business_activity(p_lifecycle_id uuid)
returns uuid language plpgsql security definer set search_path=public,extensions,pg_temp as $$
declare v_user uuid:=auth.uid(); v_id uuid; begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not exists (select 1 from public.business_activity_lifecycles l join public.staff s on s.business_id=l.business_id where l.id=p_lifecycle_id and s.user_id=v_user and coalesce(s.is_active,s.active,true) and l.state='paused') then raise exception 'Lifecycle access or state invalid'; end if;
  update public.business_activity_intervals set ended_at=now() where lifecycle_id=p_lifecycle_id and interval_type='break' and ended_at is null;
  update public.business_activity_lifecycles set state='active',updated_at=now() where id=p_lifecycle_id returning id into v_id;
  insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(p_lifecycle_id,'active',now()); return v_id;
end; $$;

create or replace function public.close_business_activity(p_lifecycle_id uuid,p_metadata jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path=public,extensions,pg_temp as $$
declare v_user uuid:=auth.uid(); v_id uuid; begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not exists (select 1 from public.business_activity_lifecycles l join public.staff s on s.business_id=l.business_id where l.id=p_lifecycle_id and s.user_id=v_user and coalesce(s.is_active,s.active,true) and l.state in ('active','paused','open')) then raise exception 'Lifecycle access or state invalid'; end if;
  update public.business_activity_intervals set ended_at=now() where lifecycle_id=p_lifecycle_id and ended_at is null;
  update public.business_activity_lifecycles set state='closed',closed_at=now(),metadata=coalesce(metadata,'{}'::jsonb)||coalesce(p_metadata,'{}'::jsonb),updated_at=now() where id=p_lifecycle_id returning id into v_id; return v_id;
end; $$;

revoke all on function public.open_business_activity(uuid,text,uuid,text,jsonb) from public;
revoke all on function public.pause_business_activity(uuid,text) from public;
revoke all on function public.resume_business_activity(uuid) from public;
revoke all on function public.close_business_activity(uuid,jsonb) from public;
grant execute on function public.open_business_activity(uuid,text,uuid,text,jsonb) to authenticated;
grant execute on function public.pause_business_activity(uuid,text) to authenticated;
grant execute on function public.resume_business_activity(uuid) to authenticated;
grant execute on function public.close_business_activity(uuid,jsonb) to authenticated;

comment on table public.business_activity_lifecycles is 'Universal Avenize lifecycle protocol: every open/start must have an explicit close/end; pauses and breaks are first-class intervals.';
