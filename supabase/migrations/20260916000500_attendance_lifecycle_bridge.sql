create or replace function public.sync_attendance_activity_lifecycle()
returns trigger
language plpgsql
security definer
set search_path=public,extensions,pg_temp
as $$
declare
  v_lifecycle uuid;
begin
  if tg_op='INSERT' and new.check_in_at is not null then
    if not exists (
      select 1 from public.business_activity_lifecycles
      where business_id=new.business_id
        and actor_staff_id=new.staff_id
        and lifecycle_type='attendance'
        and state in ('open','active','paused')
    ) then
      insert into public.business_activity_lifecycles(
        business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,started_at,timezone,metadata
      ) values (
        new.business_id,new.staff_id,'attendance_record',new.id,'attendance','active',new.check_in_at,
        coalesce((select timezone from public.attendance_policies where business_id=new.business_id limit 1),'UTC'),
        jsonb_build_object('attendance_id',new.id,'source','attendance_clock_in')
      ) returning id into v_lifecycle;
      insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at,metadata)
      values(v_lifecycle,'active',new.check_in_at,jsonb_build_object('attendance_id',new.id));
    end if;
  elsif tg_op='UPDATE' and old.check_out_at is null and new.check_out_at is not null then
    update public.business_activity_intervals i
      set ended_at=new.check_out_at
    where i.lifecycle_id in (
      select l.id from public.business_activity_lifecycles l
      where l.business_id=new.business_id and l.actor_staff_id=new.staff_id
        and l.lifecycle_type='attendance' and l.state in ('open','active','paused')
    ) and i.ended_at is null;
    update public.business_activity_lifecycles l
      set state='closed',closed_at=new.check_out_at,updated_at=now(),
          metadata=coalesce(l.metadata,'{}'::jsonb)||jsonb_build_object('attendance_id',new.id,'source','attendance_clock_out')
    where l.business_id=new.business_id and l.actor_staff_id=new.staff_id
      and l.lifecycle_type='attendance' and l.state in ('open','active','paused');
  end if;
  return new;
end;
$$;

revoke all on function public.sync_attendance_activity_lifecycle() from public;

drop trigger if exists trg_attendance_activity_lifecycle on public.attendance_records;
create trigger trg_attendance_activity_lifecycle
after insert or update of check_in_at,check_out_at on public.attendance_records
for each row execute function public.sync_attendance_activity_lifecycle();

comment on function public.sync_attendance_activity_lifecycle() is 'Bridges canonical attendance check-in/out into the universal lifecycle protocol without replacing attendance records.';
