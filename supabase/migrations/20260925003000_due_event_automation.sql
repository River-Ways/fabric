-- Scheduled due-date event bridge for the canonical business event bus.
create or replace function public.emit_due_operational_events()
returns void language plpgsql security definer
set search_path=public,extensions,auth,storage,pg_temp
as $$
declare t record;
begin
  for t in
    select id,business_id,due_date,status,assignee_id
    from public.tasks
    where business_id is not null and due_date is not null and due_date < now()
      and lower(coalesce(status,'')) not in ('done','completed','cancelled','canceled')
  loop
    perform public.emit_business_event(
      t.business_id,'task_overdue','tasks',t.id,
      jsonb_build_object('due_date',t.due_date,'status',t.status),
      jsonb_build_array(jsonb_build_object('entity_type','tasks','entity_id',t.id)),
      'system',null,'scheduled',null
    );
  end loop;
end;
$$;
revoke all on function public.emit_due_operational_events() from public,anon,authenticated;

-- Guarded: no pg_cron on a bare Postgres (CI), where cron.job does not exist.
do $$
begin
  if exists(select 1 from cron.job where jobname='avenize-reusable-processes') then
    perform cron.unschedule('avenize-reusable-processes');
  end if;
  perform cron.schedule('avenize-reusable-processes','* * * * *',
    'select public.emit_due_operational_events(); select public.run_scheduled_workflows(); select public.retry_failed_workflows();');
exception when others then null;
end $$;