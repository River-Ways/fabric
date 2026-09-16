create or replace function public.sync_meeting_activity_lifecycle()
returns trigger language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare v_staff uuid; v_lifecycle uuid;
begin
  select coalesce(NEW.staff_id, s.id) into v_staff from public.staff s where s.business_id=NEW.business_id and (s.id=NEW.staff_id or s.user_id=NEW.created_by) and coalesce(s.is_active,s.active,true) order by (s.id=NEW.staff_id) desc limit 1;
  if TG_OP='INSERT' then
    if NEW.actual_start is not null and v_staff is not null then
      if not exists (select 1 from public.business_activity_lifecycles l where l.entity_type='meeting' and l.entity_id=NEW.id and l.lifecycle_type='meeting' and l.state in ('open','active','paused')) then
        insert into public.business_activity_lifecycles(business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,timezone,metadata)
        select NEW.business_id,v_staff,'meeting',NEW.id,'meeting','active',b.timezone,jsonb_build_object('source','meeting') from public.businesses b where b.id=NEW.business_id returning id into v_lifecycle;
        if v_lifecycle is not null then insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(v_lifecycle,'active',NEW.actual_start); end if;
      end if;
    end if;
  elsif TG_OP='UPDATE' then
    if NEW.actual_start is not null and OLD.actual_start is null and v_staff is not null then
      if not exists (select 1 from public.business_activity_lifecycles l where l.entity_type='meeting' and l.entity_id=NEW.id and l.lifecycle_type='meeting' and l.state in ('open','active','paused')) then
        insert into public.business_activity_lifecycles(business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,timezone,metadata)
        select NEW.business_id,v_staff,'meeting',NEW.id,'meeting','active',b.timezone,jsonb_build_object('source','meeting') from public.businesses b where b.id=NEW.business_id returning id into v_lifecycle;
        if v_lifecycle is not null then insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(v_lifecycle,'active',NEW.actual_start); end if;
      end if;
    end if;
    if NEW.actual_end is not null and OLD.actual_end is null then
      update public.business_activity_intervals i set ended_at=NEW.actual_end where i.lifecycle_id in (select l.id from public.business_activity_lifecycles l where l.entity_type='meeting' and l.entity_id=NEW.id and l.lifecycle_type='meeting' and l.state in ('open','active','paused')) and i.ended_at is null;
      update public.business_activity_lifecycles l set state='closed',closed_at=NEW.actual_end,updated_at=now(),metadata=coalesce(l.metadata,'{}')||jsonb_build_object('close_source','meeting') where l.entity_type='meeting' and l.entity_id=NEW.id and l.lifecycle_type='meeting' and l.state in ('open','active','paused');
    end if;
  end if;
  return NEW;
end; $$;

create or replace function public.sync_task_activity_lifecycle()
returns trigger language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare v_lifecycle uuid; v_staff uuid;
begin
  if TG_OP='INSERT' then
    if NEW.status in ('in_progress','active','started') then
      v_staff := NEW.assignee_id;
      if v_staff is null then select s.id into v_staff from public.staff s where s.business_id=NEW.business_id and s.user_id=NEW.created_by and coalesce(s.is_active,s.active,true) limit 1; end if;
      if v_staff is not null and not exists (select 1 from public.business_activity_lifecycles l where l.entity_type='task' and l.entity_id=NEW.id and l.lifecycle_type='task' and l.state in ('open','active','paused')) then
        insert into public.business_activity_lifecycles(business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,timezone,metadata)
        select NEW.business_id,v_staff,'task',NEW.id,'task','active',b.timezone,jsonb_build_object('source','task') from public.businesses b where b.id=NEW.business_id returning id into v_lifecycle;
        if v_lifecycle is not null then insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(v_lifecycle,'active',now()); end if;
      end if;
    end if;
  elsif TG_OP='UPDATE' then
    if NEW.status in ('in_progress','active','started') and OLD.status not in ('in_progress','active','started') then
      v_staff := NEW.assignee_id;
      if v_staff is null then select s.id into v_staff from public.staff s where s.business_id=NEW.business_id and s.user_id=NEW.created_by and coalesce(s.is_active,s.active,true) limit 1; end if;
      if v_staff is not null and not exists (select 1 from public.business_activity_lifecycles l where l.entity_type='task' and l.entity_id=NEW.id and l.lifecycle_type='task' and l.state in ('open','active','paused')) then
        insert into public.business_activity_lifecycles(business_id,actor_staff_id,entity_type,entity_id,lifecycle_type,state,timezone,metadata)
        select NEW.business_id,v_staff,'task',NEW.id,'task','active',b.timezone,jsonb_build_object('source','task') from public.businesses b where b.id=NEW.business_id returning id into v_lifecycle;
        if v_lifecycle is not null then insert into public.business_activity_intervals(lifecycle_id,interval_type,started_at) values(v_lifecycle,'active',now()); end if;
      end if;
    elsif NEW.status in ('completed','done','closed','cancelled') and OLD.status not in ('completed','done','closed','cancelled') then
      update public.business_activity_intervals i set ended_at=now() where i.lifecycle_id in (select l.id from public.business_activity_lifecycles l where l.entity_type='task' and l.entity_id=NEW.id and l.lifecycle_type='task' and l.state in ('open','active','paused')) and i.ended_at is null;
      update public.business_activity_lifecycles l set state='closed',closed_at=now(),updated_at=now(),metadata=coalesce(l.metadata,'{}')||jsonb_build_object('close_source','task','status',NEW.status) where l.entity_type='task' and l.entity_id=NEW.id and l.lifecycle_type='task' and l.state in ('open','active','paused');
    end if;
  end if;
  return NEW;
end; $$;