create or replace function public.sync_time_entry_activity_lifecycle()
returns trigger
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_lifecycle_id uuid;
begin
  if TG_OP = 'INSERT' and NEW.status = 'active' and NEW.start_time is not null then
    if not exists (
      select 1 from public.business_activity_lifecycles l
      where l.business_id = NEW.business_id
        and l.actor_staff_id = NEW.staff_id
        and l.lifecycle_type = 'time_tracking'
        and l.state in ('open','active','paused')
    ) then
      insert into public.business_activity_lifecycles(
        business_id, actor_staff_id, entity_type, entity_id,
        lifecycle_type, state, timezone, metadata
      )
      select NEW.business_id, NEW.staff_id, 'time_entry', NEW.id,
             'time_tracking', 'active', b.timezone,
             jsonb_build_object('source','time_entry','time_entry_id',NEW.id)
      from public.businesses b where b.id = NEW.business_id
      returning id into v_lifecycle_id;

      if v_lifecycle_id is not null then
        insert into public.business_activity_intervals(lifecycle_id, interval_type, started_at)
        values (v_lifecycle_id, 'active', coalesce(NEW.start_time, now()));
      end if;
    end if;
  elsif TG_OP = 'UPDATE' and OLD.status = 'active' and NEW.status <> 'active' then
    update public.business_activity_intervals i
       set ended_at = coalesce(NEW.end_time, now())
     where i.lifecycle_id in (
       select l.id from public.business_activity_lifecycles l
       where l.entity_type = 'time_entry'
         and l.entity_id = NEW.id
         and l.lifecycle_type = 'time_tracking'
         and l.state in ('open','active','paused')
     )
       and i.ended_at is null;

    update public.business_activity_lifecycles l
       set state = 'closed', closed_at = coalesce(NEW.end_time, now()),
           updated_at = now(),
           metadata = coalesce(l.metadata,'{}'::jsonb) || jsonb_build_object('close_source','time_entry','status',NEW.status)
     where l.entity_type = 'time_entry'
       and l.entity_id = NEW.id
       and l.lifecycle_type = 'time_tracking'
       and l.state in ('open','active','paused');
  end if;
  return NEW;
end;
$$;

revoke all on function public.sync_time_entry_activity_lifecycle() from public, anon, authenticated;
grant execute on function public.sync_time_entry_activity_lifecycle() to postgres;

drop trigger if exists trg_time_entry_activity_lifecycle on public.time_entries;
create trigger trg_time_entry_activity_lifecycle
after insert or update of status, end_time on public.time_entries
for each row execute function public.sync_time_entry_activity_lifecycle();