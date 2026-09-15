-- Avenize Event Lifecycle Protocol
-- Every open/active event can be explicitly closed, cancelled, expired, or recovered.

create table if not exists public.business_event_instances (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  event_key text not null,
  category text not null check (category in ('instant','duration','workflow','transaction','scheduled','recurring')),
  title text not null,
  state text not null default 'open' check (state in ('open','active','paused','blocked','completed','cancelled','rejected','failed','expired','reversed')),
  owner_staff_id uuid references public.staff(id) on delete set null,
  opened_at timestamptz not null default now(),
  due_at timestamptz,
  closed_at timestamptz,
  outcome text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint business_event_instances_closed_state_ck check (
    (state in ('completed','cancelled','rejected','failed','expired','reversed') and closed_at is not null)
    or state in ('open','active','paused','blocked')
  )
);
create index if not exists business_event_instances_business_state_idx on public.business_event_instances(business_id,state,updated_at desc);
create index if not exists business_event_instances_owner_idx on public.business_event_instances(owner_staff_id,state,updated_at desc);
create index if not exists business_event_instances_due_idx on public.business_event_instances(business_id,due_at) where due_at is not null;

create table if not exists public.business_event_transitions (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  event_instance_id uuid not null references public.business_event_instances(id) on delete cascade,
  from_state text,
  to_state text not null,
  actor_staff_id uuid references public.staff(id) on delete set null,
  occurred_at timestamptz not null default now(),
  reason text,
  metadata jsonb not null default '{}'::jsonb
);
create index if not exists business_event_transitions_instance_idx on public.business_event_transitions(event_instance_id,occurred_at);

-- Attendance breaks are first-class duration intervals. A check-in session can
-- contain multiple non-overlapping breaks, but only one open break at a time.
create table if not exists public.attendance_breaks (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  staff_id uuid not null references public.staff(id) on delete cascade,
  attendance_record_id uuid not null references public.attendance_records(id) on delete cascade,
  break_type text not null default 'standard',
  started_at timestamptz not null,
  ended_at timestamptz,
  duration_minutes numeric(10,2),
  notes text,
  client_event_id uuid not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint attendance_breaks_interval_ck check (ended_at is null or ended_at >= started_at),
  constraint attendance_breaks_duration_ck check (duration_minutes is null or duration_minutes >= 0)
);
create index if not exists attendance_breaks_record_idx on public.attendance_breaks(attendance_record_id,started_at);
create index if not exists attendance_breaks_staff_idx on public.attendance_breaks(staff_id,started_at desc);
create unique index if not exists attendance_breaks_one_open_per_record_idx
  on public.attendance_breaks(attendance_record_id) where ended_at is null;

-- Extend the attendance event vocabulary without weakening the existing event
-- audit trail.
alter table public.attendance_events drop constraint if exists attendance_events_event_type_check;
alter table public.attendance_events add constraint attendance_events_event_type_check
  check (event_type in ('clock_in','clock_out','break_start','break_end','correction_requested','correction_approved','correction_rejected'));

alter table public.business_event_instances enable row level security;
alter table public.business_event_transitions enable row level security;
alter table public.attendance_breaks enable row level security;
revoke all on public.business_event_instances from anon;
revoke all on public.business_event_transitions from anon;
revoke all on public.attendance_breaks from anon;
grant select on public.business_event_instances to authenticated;
grant select on public.business_event_transitions to authenticated;
grant select on public.attendance_breaks to authenticated;

drop policy if exists business_event_instances_select on public.business_event_instances;
create policy business_event_instances_select on public.business_event_instances
for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and me.business_id=business_event_instances.business_id));
drop policy if exists business_event_transitions_select on public.business_event_transitions;
create policy business_event_transitions_select on public.business_event_transitions
for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and me.business_id=business_event_transitions.business_id));
drop policy if exists attendance_breaks_select on public.attendance_breaks;
create policy attendance_breaks_select on public.attendance_breaks
for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and (me.id=attendance_breaks.staff_id or (me.business_id=attendance_breaks.business_id and me.role in ('owner','admin','manager','team_lead')))));

create or replace function public.start_attendance_break(
  p_break_type text default 'standard',
  p_notes text default null,
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
  v_staff public.staff%rowtype;
  v_record public.attendance_records%rowtype;
  v_break public.attendance_breaks%rowtype;
  v_now timestamptz := now();
  v_local_date date;
  v_event_id uuid;
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  select * into v_record from public.attendance_records where staff_id=v_staff.id and date=(v_now at time zone coalesce((select timezone from public.attendance_policies where business_id=v_staff.business_id),'Africa/Lagos'))::date for update;
  if v_record.id is null or v_record.check_in_at is null then raise exception using errcode='P0001',message='NOT_CLOCKED_IN'; end if;
  if v_record.check_out_at is not null then raise exception using errcode='P0001',message='ALREADY_CLOCKED_OUT'; end if;
  if exists (select 1 from public.attendance_breaks where attendance_record_id=v_record.id and ended_at is null) then
    return jsonb_build_object('ok',true,'duplicate',true,'status','on_break');
  end if;
  insert into public.attendance_breaks(business_id,staff_id,attendance_record_id,break_type,started_at,notes,client_event_id)
  values(v_staff.business_id,v_staff.id,v_record.id,coalesce(nullif(trim(p_break_type),''),'standard'),v_now,p_notes,p_client_event_id)
  returning * into v_break;
  insert into public.attendance_events(business_id,staff_id,attendance_record_id,event_type,client_event_id,captured_at,server_received_at,evidence)
  values(v_staff.business_id,v_staff.id,v_record.id,'break_start',p_client_event_id,v_now,v_now,jsonb_build_object('break_id',v_break.id,'break_type',v_break.break_type));
  return jsonb_build_object('ok',true,'duplicate',false,'break_id',v_break.id,'status','on_break','started_at',v_break.started_at);
exception when unique_violation then
  return jsonb_build_object('ok',true,'duplicate',true,'status','on_break');
end;
$$;

create or replace function public.end_attendance_break(
  p_notes text default null,
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare
  v_staff public.staff%rowtype;
  v_break public.attendance_breaks%rowtype;
  v_now timestamptz := now();
  v_duration numeric;
  v_event_id uuid;
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  select * into v_break from public.attendance_breaks where staff_id=v_staff.id and ended_at is null order by started_at desc limit 1 for update;
  if v_break.id is null then raise exception using errcode='P0001',message='NO_OPEN_BREAK'; end if;
  v_duration:=greatest(0,extract(epoch from (v_now-v_break.started_at))/60.0);
  update public.attendance_breaks
    set ended_at=v_now,duration_minutes=round(v_duration,2),notes=coalesce(p_notes,notes),updated_at=v_now
    where id=v_break.id
    returning * into v_break;
  insert into public.attendance_events(business_id,staff_id,attendance_record_id,event_type,client_event_id,captured_at,server_received_at,evidence)
  values(v_staff.business_id,v_staff.id,v_break.attendance_record_id,'break_end',p_client_event_id,v_now,v_now,jsonb_build_object('break_id',v_break.id,'duration_minutes',v_break.duration_minutes));
  return jsonb_build_object('ok',true,'duplicate',false,'break_id',v_break.id,'status','working','ended_at',v_break.ended_at,'duration_minutes',v_break.duration_minutes);
exception when unique_violation then
  return jsonb_build_object('ok',true,'duplicate',true,'status','working');
end;
$$;

-- Checkout must not silently close an attendance session with an open break.
-- Existing clients receive an explicit, actionable error instead.
create or replace function public.assert_no_open_attendance_break(p_attendance_record_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
begin
  if exists (select 1 from public.attendance_breaks where attendance_record_id=p_attendance_record_id and ended_at is null) then
    raise exception using errcode='P0001',message='OPEN_BREAK_MUST_BE_ENDED';
  end if;
end;
$$;

revoke all on function public.start_attendance_break(text,text,uuid) from public,anon;
revoke all on function public.end_attendance_break(text,uuid) from public,anon;
revoke all on function public.assert_no_open_attendance_break(uuid) from public,anon;
grant execute on function public.start_attendance_break(text,text,uuid) to authenticated;
grant execute on function public.end_attendance_break(text,uuid) to authenticated;

after_noop_placeholder;
