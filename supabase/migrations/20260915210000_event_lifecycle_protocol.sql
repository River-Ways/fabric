-- Avenize Event Lifecycle Protocol
-- Open/active events expose a valid closure, exception, or recovery path.

create table if not exists public.business_event_instances (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  event_key text not null,
  category text not null check (category in ('instant','duration','workflow','transaction','scheduled','recurring')),
  title text not null,
  state text not null default 'open' check (state in ('open','active','paused','blocked','completed','cancelled','rejected','failed','expired','reversed')),
  owner_staff_id uuid references public.staff(id) on delete set null,
  opened_at timestamptz not null default now(), due_at timestamptz, closed_at timestamptz,
  outcome text, metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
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
  from_state text, to_state text not null,
  actor_staff_id uuid references public.staff(id) on delete set null,
  occurred_at timestamptz not null default now(), reason text,
  metadata jsonb not null default '{}'::jsonb
);
create index if not exists business_event_transitions_instance_idx on public.business_event_transitions(event_instance_id,occurred_at);

create table if not exists public.business_event_lifecycle_rules (
  event_key text not null,
  from_state text not null,
  to_state text not null,
  action_key text not null,
  label text not null,
  requires_reason boolean not null default false,
  primary key (event_key,from_state,to_state)
);
create index if not exists business_event_lifecycle_rules_event_idx on public.business_event_lifecycle_rules(event_key,from_state);

create table if not exists public.attendance_breaks (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  staff_id uuid not null references public.staff(id) on delete cascade,
  attendance_record_id uuid not null references public.attendance_records(id) on delete cascade,
  break_type text not null default 'standard',
  started_at timestamptz not null, ended_at timestamptz,
  duration_minutes numeric(10,2), notes text,
  client_event_id uuid not null unique,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  constraint attendance_breaks_interval_ck check (ended_at is null or ended_at >= started_at),
  constraint attendance_breaks_duration_ck check (duration_minutes is null or duration_minutes >= 0)
);
create index if not exists attendance_breaks_record_idx on public.attendance_breaks(attendance_record_id,started_at);
create index if not exists attendance_breaks_staff_idx on public.attendance_breaks(staff_id,started_at desc);
create unique index if not exists attendance_breaks_one_open_per_record_idx on public.attendance_breaks(attendance_record_id) where ended_at is null;

alter table public.attendance_events drop constraint if exists attendance_events_event_type_check;
alter table public.attendance_events add constraint attendance_events_event_type_check
  check (event_type in ('clock_in','clock_out','break_start','break_end','correction_requested','correction_approved','correction_rejected'));

alter table public.business_event_instances enable row level security;
alter table public.business_event_transitions enable row level security;
alter table public.business_event_lifecycle_rules enable row level security;
alter table public.attendance_breaks enable row level security;
revoke all on public.business_event_instances from anon;
revoke all on public.business_event_transitions from anon;
revoke all on public.business_event_lifecycle_rules from anon;
revoke all on public.attendance_breaks from anon;
grant select on public.business_event_instances to authenticated;
grant select on public.business_event_transitions to authenticated;
grant select on public.business_event_lifecycle_rules to authenticated;
grant select on public.attendance_breaks to authenticated;

drop policy if exists business_event_instances_select on public.business_event_instances;
create policy business_event_instances_select on public.business_event_instances for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and me.business_id=business_event_instances.business_id));
drop policy if exists business_event_transitions_select on public.business_event_transitions;
create policy business_event_transitions_select on public.business_event_transitions for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and me.business_id=business_event_transitions.business_id));
drop policy if exists business_event_lifecycle_rules_select on public.business_event_lifecycle_rules;
create policy business_event_lifecycle_rules_select on public.business_event_lifecycle_rules for select to authenticated using (true);
drop policy if exists attendance_breaks_select on public.attendance_breaks;
create policy attendance_breaks_select on public.attendance_breaks for select to authenticated
using (exists (select 1 from public.staff me where me.user_id=(select auth.uid()) and (me.id=attendance_breaks.staff_id or (me.business_id=attendance_breaks.business_id and me.role in ('owner','admin','manager','team_lead')))));

-- Canonical transition rules. Domains can use the same contract without inventing bespoke state behavior.
insert into public.business_event_lifecycle_rules(event_key,from_state,to_state,action_key,label,requires_reason)
select x.event_key,x.from_state,x.to_state,x.action_key,x.label,x.requires_reason
from (values
('attendance','open','active','start','Start',false),('attendance','active','completed','close','Check out',false),('attendance','active','paused','pause','Pause',false),('attendance','paused','active','resume','Resume',false),('attendance','active','cancelled','cancel','Cancel',true),
('attendance_break','open','active','start','Start break',false),('attendance_break','active','completed','close','End break',false),('attendance_break','active','cancelled','cancel','Cancel break',true),
('meeting','open','active','start','Start meeting',false),('meeting','active','completed','close','End meeting',false),('meeting','active','paused','pause','Pause meeting',false),('meeting','paused','active','resume','Resume meeting',false),('meeting','open','cancelled','cancel','Cancel meeting',true),('meeting','active','cancelled','cancel','Cancel meeting',true),
('task','open','active','start','Start',false),('task','active','completed','complete','Complete',false),('task','active','paused','pause','Pause',false),('task','paused','active','resume','Resume',false),('task','open','cancelled','cancel','Cancel',true),('task','active','cancelled','cancel','Cancel',true),('task','active','blocked','block','Mark blocked',true),('task','blocked','active','resume','Resume',false),
('project','open','active','start','Start project',false),('project','active','completed','complete','Complete project',false),('project','active','paused','pause','Pause project',false),('project','paused','active','resume','Resume project',false),('project','active','blocked','block','Mark blocked',true),('project','blocked','active','resume','Resume',false),('project','active','cancelled','cancel','Cancel project',true),
('leave','open','active','start','Start leave',false),('leave','active','completed','return','Record return',false),('leave','open','rejected','reject','Reject',true),('leave','open','cancelled','cancel','Withdraw',true),('leave','active','cancelled','cancel','End early',true),
('lead','open','active','qualify','Qualify',false),('lead','active','completed','convert','Convert',false),('lead','active','rejected','disqualify','Disqualify',true),('lead','open','cancelled','cancel','Close',true),
('opportunity','open','active','start','Open opportunity',false),('opportunity','active','completed','win','Mark won',false),('opportunity','active','rejected','lose','Mark lost',true),('opportunity','active','paused','pause','Pause',false),('opportunity','paused','active','resume','Resume',false),
('request','open','active','assign','Start processing',false),('request','active','completed','fulfill','Fulfill',false),('request','active','rejected','reject','Reject',true),('request','open','cancelled','cancel','Cancel',true),('request','active','cancelled','cancel','Cancel',true),
('quote','open','active','send','Send quote',false),('quote','active','completed','accept','Accept',false),('quote','active','rejected','reject','Reject',true),('quote','active','expired','expire','Expire',false),('quote','open','cancelled','cancel','Cancel',true),
('support_case','open','active','assign','Start investigation',false),('support_case','active','completed','resolve','Resolve',false),('support_case','completed','active','reopen','Reopen',true),('support_case','active','paused','pause','Pause',true),('support_case','paused','active','resume','Resume',false),('support_case','open','cancelled','cancel','Close',true),
('complaint','open','active','investigate','Investigate',false),('complaint','active','completed','resolve','Resolve',false),('complaint','active','blocked','escalate','Escalate',true),('complaint','blocked','active','resume','Resume',false),
('approval','open','active','review','Review',false),('approval','active','completed','approve','Approve',false),('approval','active','rejected','reject','Reject',true),('approval','open','cancelled','withdraw','Withdraw',true),
('contract','open','active','execute','Activate',false),('contract','active','completed','terminate','Terminate',true),('contract','open','cancelled','cancel','Cancel',true),('contract','active','expired','expire','Expire',false),
('customer_onboarding','open','active','start','Start onboarding',false),('customer_onboarding','active','completed','complete','Complete onboarding',false),('customer_onboarding','active','blocked','block','Mark blocked',true),('customer_onboarding','blocked','active','resume','Resume',false),('customer_onboarding','open','cancelled','cancel','Abandon',true),
('training','open','active','start','Start training',false),('training','active','completed','complete','Complete training',false),('training','active','cancelled','withdraw','Withdraw',true),
('interview','open','active','start','Start interview',false),('interview','active','completed','complete','Complete interview',false),('interview','open','cancelled','cancel','Cancel',true),('interview','open','expired','no_show','Mark no-show',true),
('invoice','open','active','issue','Issue invoice',false),('invoice','active','completed','settle','Mark paid',false),('invoice','active','reversed','void','Void/reverse',true),('invoice','open','cancelled','cancel','Cancel',true),('invoice','active','failed','fail','Mark failed',true),
('payment','open','active','process','Process payment',false),('payment','active','completed','settle','Settle payment',false),('payment','active','failed','fail','Mark failed',true),('payment','completed','reversed','reverse','Reverse payment',true),('payment','open','expired','expire','Expire',false),
('expense','open','active','review','Review expense',false),('expense','active','completed','pay','Mark paid',false),('expense','active','rejected','reject','Reject',true),('expense','open','cancelled','cancel','Withdraw',true),
('purchase','open','active','approve','Process purchase',false),('purchase','active','completed','receive','Mark received',false),('purchase','active','rejected','reject','Reject',true),('purchase','open','cancelled','cancel','Cancel',true),
('order','open','active','confirm','Confirm order',false),('order','active','completed','fulfill','Fulfill order',false),('order','active','cancelled','cancel','Cancel order',true),('order','completed','reversed','return','Return/reverse',true),
('refund','open','active','process','Process refund',false),('refund','active','completed','settle','Complete refund',false),('refund','active','failed','fail','Fail refund',true),('refund','open','cancelled','cancel','Cancel refund',true),
('subscription','open','active','activate','Activate subscription',false),('subscription','active','completed','cancel','Cancel subscription',true),('subscription','active','expired','expire','Expire subscription',false),('subscription','active','paused','pause','Pause subscription',false),('subscription','paused','active','resume','Resume subscription',false),
('inventory_movement','open','active','process','Process movement',false),('inventory_movement','active','completed','receive','Complete movement',false),('inventory_movement','active','failed','fail','Fail movement',true),('inventory_movement','open','cancelled','cancel','Cancel movement',true),
('delivery','open','active','dispatch','Dispatch',false),('delivery','active','completed','deliver','Mark delivered',false),('delivery','active','failed','fail','Mark failed',true),('delivery','completed','reversed','return','Mark returned',true),
('appointment','open','active','start','Start appointment',false),('appointment','active','completed','complete','Complete appointment',false),('appointment','open','cancelled','cancel','Cancel',true),('appointment','open','expired','no_show','Mark no-show',true),
('campaign','open','active','launch','Launch campaign',false),('campaign','active','completed','complete','Complete campaign',false),('campaign','active','paused','pause','Pause campaign',false),('campaign','paused','active','resume','Resume campaign',false),('campaign','open','cancelled','cancel','Cancel campaign',true),
('follow_up','open','active','start','Start follow-up',false),('follow_up','active','completed','complete','Complete follow-up',false),('follow_up','open','cancelled','cancel','Cancel follow-up',true),('follow_up','open','expired','expire','Expire',false),
('payroll_run','open','active','process','Process payroll',false),('payroll_run','active','completed','complete','Complete payroll',false),('payroll_run','active','failed','fail','Fail payroll',true),('payroll_run','open','cancelled','cancel','Cancel payroll',true),
('performance_review','open','active','start','Start review',false),('performance_review','active','completed','complete','Complete review',false),('performance_review','open','cancelled','cancel','Cancel review',true)
) as x(event_key,from_state,to_state,action_key,label,requires_reason)
where not exists (select 1 from public.business_event_lifecycle_rules r where r.event_key=x.event_key and r.from_state=x.from_state and r.to_state=x.to_state);

create or replace function public.create_business_event(
  p_event_key text,
  p_category text,
  p_title text,
  p_owner_staff_id uuid default null,
  p_due_at timestamptz default null,
  p_metadata jsonb default '{}'::jsonb,
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_staff public.staff%rowtype; v_owner public.staff%rowtype; v_id uuid; v_category text;
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  if not exists (select 1 from public.business_event_lifecycle_rules where event_key=p_event_key) then raise exception using errcode='P0001',message='UNKNOWN_EVENT_TYPE'; end if;
  v_category:=p_category;
  if p_owner_staff_id is not null then
    select * into v_owner from public.staff where id=p_owner_staff_id and business_id=v_staff.business_id;
    if v_owner.id is null then raise exception using errcode='42501',message='OWNER_NOT_IN_BUSINESS'; end if;
  else v_owner:=v_staff; end if;
  insert into public.business_event_instances(business_id,event_key,category,title,state,owner_staff_id,due_at,metadata)
  values(v_staff.business_id,p_event_key,v_category,trim(p_title),'open',v_owner.id,p_due_at,coalesce(p_metadata,'{}'::jsonb)) returning id into v_id;
  insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,metadata)
  values(v_staff.business_id,v_id,null,'open',v_staff.id,jsonb_build_object('client_event_id',p_client_event_id));
  return jsonb_build_object('ok',true,'event_id',v_id,'state','open','event_key',p_event_key);
end; $$;

create or replace function public.transition_business_event(
  p_event_instance_id uuid,
  p_to_state text,
  p_reason text default null,
  p_metadata jsonb default '{}'::jsonb,
  p_client_event_id uuid default gen_random_uuid()
) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_staff public.staff%rowtype; v_event public.business_event_instances%rowtype; v_rule public.business_event_lifecycle_rules%rowtype; v_now timestamptz:=now();
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  select * into v_event from public.business_event_instances where id=p_event_instance_id and business_id=v_staff.business_id for update;
  if v_event.id is null then raise exception using errcode='P0002',message='EVENT_NOT_FOUND'; end if;
  if v_event.owner_staff_id is distinct from v_staff.id and v_staff.role not in ('owner','admin','manager','team_lead') then raise exception using errcode='42501',message='EVENT_NOT_ASSIGNED_TO_USER'; end if;
  select * into v_rule from public.business_event_lifecycle_rules where event_key=v_event.event_key and from_state=v_event.state and to_state=p_to_state;
  if v_rule.event_key is null then raise exception using errcode='P0001',message='INVALID_EVENT_TRANSITION'; end if;
  if v_rule.requires_reason and nullif(trim(p_reason),'') is null then raise exception using errcode='P0001',message='REASON_REQUIRED'; end if;
  update public.business_event_instances
  set state=p_to_state, closed_at=case when p_to_state in ('completed','cancelled','rejected','failed','expired','reversed') then coalesce(closed_at,v_now) else null end,
      outcome=coalesce(nullif(trim(p_reason),''),outcome),metadata=coalesce(metadata,'{}'::jsonb)||coalesce(p_metadata,'{}'::jsonb),updated_at=v_now
  where id=v_event.id;
  insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,reason,metadata)
  values(v_event.business_id,v_event.id,v_event.state,p_to_state,v_staff.id,v_now,p_reason,coalesce(p_metadata,'{}'::jsonb)||jsonb_build_object('client_event_id',p_client_event_id));
  return jsonb_build_object('ok',true,'event_id',v_event.id,'from_state',v_event.state,'state',p_to_state,'closed_at',case when p_to_state in ('completed','cancelled','rejected','failed','expired','reversed') then v_now else null end,'action_key',v_rule.action_key);
end; $$;

create or replace function public.start_attendance_break(p_break_type text default 'standard',p_notes text default null,p_client_event_id uuid default gen_random_uuid()) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_staff public.staff%rowtype; v_record public.attendance_records%rowtype; v_break public.attendance_breaks%rowtype; v_now timestamptz:=now();
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  select * into v_record from public.attendance_records where staff_id=v_staff.id and date=(v_now at time zone coalesce((select timezone from public.attendance_policies where business_id=v_staff.business_id),'Africa/Lagos'))::date for update;
  if v_record.id is null or v_record.check_in_at is null then raise exception using errcode='P0001',message='NOT_CLOCKED_IN'; end if;
  if v_record.check_out_at is not null then raise exception using errcode='P0001',message='ALREADY_CLOCKED_OUT'; end if;
  if exists (select 1 from public.attendance_breaks where attendance_record_id=v_record.id and ended_at is null) then return jsonb_build_object('ok',true,'duplicate',true,'status','on_break'); end if;
  insert into public.attendance_breaks(business_id,staff_id,attendance_record_id,break_type,started_at,notes,client_event_id)
  values(v_staff.business_id,v_staff.id,v_record.id,coalesce(nullif(trim(p_break_type),''),'standard'),v_now,p_notes,p_client_event_id) returning * into v_break;
  insert into public.attendance_events(business_id,staff_id,attendance_record_id,event_type,client_event_id,captured_at,server_received_at,evidence)
  values(v_staff.business_id,v_staff.id,v_record.id,'break_start',p_client_event_id,v_now,v_now,jsonb_build_object('break_id',v_break.id,'break_type',v_break.break_type));
  return jsonb_build_object('ok',true,'duplicate',false,'break_id',v_break.id,'status','on_break','started_at',v_break.started_at);
exception when unique_violation then return jsonb_build_object('ok',true,'duplicate',true,'status','on_break');
end; $$;

create or replace function public.end_attendance_break(p_notes text default null,p_client_event_id uuid default gen_random_uuid()) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare v_staff public.staff%rowtype; v_break public.attendance_breaks%rowtype; v_now timestamptz:=now(); v_duration numeric;
begin
  select * into v_staff from public.staff where user_id=(select auth.uid()) limit 1;
  if v_staff.id is null then raise exception using errcode='42501',message='STAFF_NOT_FOUND'; end if;
  select * into v_break from public.attendance_breaks where staff_id=v_staff.id and ended_at is null order by started_at desc limit 1 for update;
  if v_break.id is null then raise exception using errcode='P0001',message='NO_OPEN_BREAK'; end if;
  v_duration:=greatest(0,extract(epoch from(v_now-v_break.started_at))/60.0);
  update public.attendance_breaks set ended_at=v_now,duration_minutes=round(v_duration,2),notes=coalesce(p_notes,notes),updated_at=v_now where id=v_break.id returning * into v_break;
  insert into public.attendance_events(business_id,staff_id,attendance_record_id,event_type,client_event_id,captured_at,server_received_at,evidence)
  values(v_staff.business_id,v_staff.id,v_break.attendance_record_id,'break_end',p_client_event_id,v_now,v_now,jsonb_build_object('break_id',v_break.id,'duration_minutes',v_break.duration_minutes));
  return jsonb_build_object('ok',true,'duplicate',false,'break_id',v_break.id,'status','working','ended_at',v_break.ended_at,'duration_minutes',v_break.duration_minutes);
exception when unique_violation then return jsonb_build_object('ok',true,'duplicate',true,'status','working');
end; $$;

-- A checkout is a closure operation. It must never silently close an open break.
create or replace function public.guard_attendance_checkout() returns trigger
language plpgsql security invoker set search_path=''
as $$
begin
  if new.check_out_at is not null and (old.check_out_at is null or old.check_out_at is distinct from new.check_out_at) then
    if exists (select 1 from public.attendance_breaks where attendance_record_id=new.id and ended_at is null) then
      raise exception using errcode='P0001',message='OPEN_BREAK_MUST_BE_ENDED';
    end if;
  end if;
  return new;
end; $$;
drop trigger if exists attendance_records_checkout_guard on public.attendance_records;
create trigger attendance_records_checkout_guard before update of check_out_at on public.attendance_records for each row execute function public.guard_attendance_checkout();

revoke all on function public.create_business_event(text,text,text,uuid,timestamptz,jsonb,uuid) from public,anon;
revoke all on function public.transition_business_event(uuid,text,text,jsonb,uuid) from public,anon;
revoke all on function public.start_attendance_break(text,text,uuid) from public,anon;
revoke all on function public.end_attendance_break(text,uuid) from public,anon;
grant execute on function public.create_business_event(text,text,text,uuid,timestamptz,jsonb,uuid) to authenticated;
grant execute on function public.transition_business_event(uuid,text,text,jsonb,uuid) to authenticated;
grant execute on function public.start_attendance_break(text,text,uuid) to authenticated;
grant execute on function public.end_attendance_break(text,uuid) to authenticated;

notify pgrst,'reload schema';