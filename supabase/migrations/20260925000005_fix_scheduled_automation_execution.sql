-- Run scheduled automations through the canonical SQL executor.
-- This avoids depending on an unconfigured Edge Function secret for pg_cron.
create or replace function public.execute_due_automations()
returns void
language plpgsql
security definer
set search_path=public,extensions,auth,storage,pg_temp
as $$
declare
  due record;
begin
  for due in
    select id,business_id,trigger_type,trigger_config
    from public.automations
    where trigger_type in ('schedule','scheduled')
      and enabled=true
      and next_run_at is not null
      and next_run_at <= now()
    order by next_run_at
    limit 50
    for update skip locked
  loop
    begin
      perform public.execute_automation_action(
        due.id,
        jsonb_build_object(
          'trigger_type',due.trigger_type,
          'scheduled_at',now(),
          'business_id',due.business_id
        )
      );
      update public.automations
      set next_run_at=date_trunc('hour',now())+interval '1 hour',
          updated_at=now()
      where id=due.id;
    exception when others then
      update public.automations
      set last_run_at=now(),last_run_status='failed',updated_at=now()
      where id=due.id;
    end;
  end loop;
end;
$$;