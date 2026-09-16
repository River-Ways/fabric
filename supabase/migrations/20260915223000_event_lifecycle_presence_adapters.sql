-- Domain-specific lifecycle adapters for presence/field work.
-- These records have richer temporal semantics than a simple status column.

insert into public.business_event_lifecycle_rules(event_key,from_state,to_state,action_key,label,requires_reason)
select x.event_key,x.from_state,x.to_state,x.action_key,x.label,x.requires_reason
from (values
  ('field_visit','open','active','accept','Accept visit',false),
  ('field_visit','active','completed','complete','Complete visit',false),
  ('field_visit','open','cancelled','cancel','Cancel visit',true),
  ('field_visit','active','cancelled','cancel','Cancel visit',true),
  ('field_visit','active','paused','pause','Pause visit',true),
  ('field_visit','paused','active','resume','Resume visit',false),
  ('field_visit','active','failed','fail','Mark unsuccessful',true),
  ('field_visit','open','expired','no_show','Mark no-show',true)
) as x(event_key,from_state,to_state,action_key,label,requires_reason)
where not exists (
  select 1 from public.business_event_lifecycle_rules r
  where r.event_key=x.event_key and r.from_state=x.from_state and r.to_state=x.to_state
);

create or replace function public.sync_attendance_event_instance()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
declare
  v_business_id uuid := new.business_id;
  v_source_id uuid := new.id;
  v_owner uuid := new.staff_id;
  v_state text;
  v_instance_id uuid;
  v_old_state text;
  v_title text := 'Attendance — ' || coalesce(new.date::text,'today');
begin
  if v_business_id is null or v_source_id is null or v_owner is null then return new; end if;

  v_state := case
    when new.check_out_at is not null then 'completed'
    when new.check_in_at is not null then 'active'
    else 'open'
  end;

  select event_instance_id into v_instance_id
  from public.business_event_bindings
  where business_id=v_business_id and source_table='attendance_records' and source_record_id=v_source_id
  for update;

  if v_instance_id is null then
    insert into public.business_event_instances(
      business_id,event_key,category,title,state,owner_staff_id,opened_at,closed_at,outcome,metadata
    ) values (
      v_business_id,'attendance','duration',v_title,v_state,
      v_owner,coalesce(new.check_in_at,now()),
      case when v_state='completed' then new.check_out_at else null end,
      case when v_state='completed' then 'checked_out' else null end,
      jsonb_build_object('source_table','attendance_records','source_record_id',v_source_id,'date',new.date)
    ) returning id into v_instance_id;

    insert into public.business_event_bindings(business_id,event_instance_id,source_table,source_record_id,event_key)
    values(v_business_id,v_instance_id,'attendance_records',v_source_id,'attendance');

    insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
    values(v_business_id,v_instance_id,null,v_state,v_owner,coalesce(new.check_in_at,new.created_at,now()),jsonb_build_object('source_sync',true));
  else
    select state into v_old_state from public.business_event_instances where id=v_instance_id for update;
    update public.business_event_instances
    set state=v_state,
        title=v_title,
        owner_staff_id=v_owner,
        opened_at=coalesce(new.check_in_at,opened_at,now()),
        closed_at=case when v_state='completed' then coalesce(new.check_out_at,closed_at,now()) else null end,
        outcome=case when v_state='completed' then 'checked_out' else null end,
        metadata=coalesce(metadata,'{}'::jsonb) || jsonb_build_object('check_in_at',new.check_in_at,'check_out_at',new.check_out_at),
        updated_at=now()
    where id=v_instance_id;
    if v_old_state is distinct from v_state then
      insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
      values(v_business_id,v_instance_id,v_old_state,v_state,v_owner,now(),jsonb_build_object('source_sync',true));
    end if;
  end if;
  return new;
exception when others then
  raise warning 'Avenize attendance lifecycle sync skipped for %: %',new.id,sqlerrm;
  return new;
end;
$$;

drop trigger if exists avenize_attendance_lifecycle_sync on public.attendance_records;
create trigger avenize_attendance_lifecycle_sync
after insert or update of check_in_at,check_out_at on public.attendance_records
for each row execute function public.sync_attendance_event_instance();

create or replace function public.sync_field_visit_event_instance()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
declare
  v_business_id uuid := new.business_id;
  v_source_id uuid := new.id;
  v_owner uuid := new.assigned_staff_id;
  v_state text;
  v_instance_id uuid;
  v_old_state text;
  v_title text := 'Field visit — ' || coalesce(nullif(new.customer_name,''),'Customer');
begin
  if v_business_id is null or v_source_id is null or v_owner is null then return new; end if;
  v_state := public.lifecycle_normalize_state(new.status);
  if new.status='assigned' or new.status='accepted' or new.status='en_route' or new.status='arrived' or new.status='verified' then
    v_state := case when new.status='assigned' then 'open' else 'active' end;
  elsif new.status='customer_unavailable' or new.status='unverified' then
    v_state := 'failed';
  elsif new.status='rescheduled' then
    v_state := 'open';
  end if;

  select event_instance_id into v_instance_id
  from public.business_event_bindings
  where business_id=v_business_id and source_table='field_visits' and source_record_id=v_source_id
  for update;

  if v_instance_id is null then
    insert into public.business_event_instances(
      business_id,event_key,category,title,state,owner_staff_id,opened_at,due_at,closed_at,outcome,metadata
    ) values (
      v_business_id,'field_visit','duration',v_title,v_state,v_owner,
      coalesce(new.arrived_at,new.scheduled_at,new.created_at,now()),new.scheduled_at,
      case when v_state in ('completed','cancelled','failed','expired') then coalesce(new.completed_at,now()) else null end,
      case when v_state in ('completed','cancelled','failed','expired') then new.outcome else null end,
      jsonb_build_object('source_table','field_visits','source_record_id',v_source_id,'source_status',new.status)
    ) returning id into v_instance_id;
    insert into public.business_event_bindings(business_id,event_instance_id,source_table,source_record_id,event_key)
    values(v_business_id,v_instance_id,'field_visits',v_source_id,'field_visit');
    insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
    values(v_business_id,v_instance_id,null,v_state,v_owner,now(),jsonb_build_object('source_sync',true));
  else
    select state into v_old_state from public.business_event_instances where id=v_instance_id for update;
    update public.business_event_instances
    set state=v_state,title=v_title,owner_staff_id=v_owner,due_at=new.scheduled_at,
        closed_at=case when v_state in ('completed','cancelled','failed','expired') then coalesce(closed_at,new.completed_at,now()) else null end,
        outcome=case when v_state in ('completed','cancelled','failed','expired') then coalesce(new.outcome,new.status) else null end,
        metadata=coalesce(metadata,'{}'::jsonb) || jsonb_build_object('source_status',new.status),updated_at=now()
    where id=v_instance_id;
    if v_old_state is distinct from v_state then
      insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
      values(v_business_id,v_instance_id,v_old_state,v_state,v_owner,now(),jsonb_build_object('source_sync',true,'source_status',new.status));
    end if;
  end if;
  return new;
exception when others then
  raise warning 'Avenize field visit lifecycle sync skipped for %: %',new.id,sqlerrm;
  return new;
end;
$$;

drop trigger if exists avenize_field_visit_lifecycle_sync on public.field_visits;
create trigger avenize_field_visit_lifecycle_sync
after insert or update of status,scheduled_at,arrived_at,completed_at,outcome on public.field_visits
for each row execute function public.sync_field_visit_event_instance();

-- Trigger-only helpers must never be callable as a public SQL API.
revoke all on function public.sync_attendance_event_instance() from public,anon,authenticated;
revoke all on function public.sync_field_visit_event_instance() from public,anon,authenticated;

-- The Action Center consumes lifecycle and presence changes in real time.
do $$
begin
  begin alter publication supabase_realtime add table public.business_event_instances; exception when duplicate_object then null; when undefined_object then null; end;
  begin alter publication supabase_realtime add table public.business_event_transitions; exception when duplicate_object then null; when undefined_object then null; end;
  begin alter publication supabase_realtime add table public.attendance_breaks; exception when duplicate_object then null; when undefined_object then null; end;
end $$;

notify pgrst,'reload schema';
