-- attendance_records has no created_at column; use the authoritative check-in time
-- (or transaction time) when writing the initial lifecycle transition.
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
  v_state := case when new.check_out_at is not null then 'completed' when new.check_in_at is not null then 'active' else 'open' end;

  select event_instance_id into v_instance_id
  from public.business_event_bindings
  where business_id=v_business_id and source_table='attendance_records' and source_record_id=v_source_id
  for update;

  if v_instance_id is null then
    insert into public.business_event_instances(business_id,event_key,category,title,state,owner_staff_id,opened_at,closed_at,outcome,metadata)
    values(v_business_id,'attendance','duration',v_title,v_state,v_owner,coalesce(new.check_in_at,now()),case when v_state='completed' then new.check_out_at else null end,case when v_state='completed' then 'checked_out' else null end,jsonb_build_object('source_table','attendance_records','source_record_id',v_source_id,'date',new.date))
    returning id into v_instance_id;
    insert into public.business_event_bindings(business_id,event_instance_id,source_table,source_record_id,event_key)
    values(v_business_id,v_instance_id,'attendance_records',v_source_id,'attendance');
    insert into public.business_event_transitions(business_id,event_instance_id,from_state,to_state,actor_staff_id,occurred_at,metadata)
    values(v_business_id,v_instance_id,null,v_state,v_owner,coalesce(new.check_in_at,now()),jsonb_build_object('source_sync',true));
  else
    select state into v_old_state from public.business_event_instances where id=v_instance_id for update;
    update public.business_event_instances
    set state=v_state,title=v_title,owner_staff_id=v_owner,opened_at=coalesce(new.check_in_at,opened_at,now()),closed_at=case when v_state='completed' then coalesce(new.check_out_at,closed_at,now()) else null end,outcome=case when v_state='completed' then 'checked_out' else null end,metadata=coalesce(metadata,'{}'::jsonb)||jsonb_build_object('check_in_at',new.check_in_at,'check_out_at',new.check_out_at),updated_at=now()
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
revoke all on function public.sync_attendance_event_instance() from public,anon,authenticated;
