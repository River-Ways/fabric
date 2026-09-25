create or replace function public.ensure_scheduled_automation_first_run()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.trigger_type in ('schedule','scheduled') and new.enabled = true and new.next_run_at is null then
    new.next_run_at := date_trunc('hour', now()) + interval '1 hour';
  end if;
  return new;
end;
$$;

revoke all on function public.ensure_scheduled_automation_first_run() from public;
grant execute on function public.ensure_scheduled_automation_first_run() to authenticated;

drop trigger if exists trg_ensure_scheduled_automation_first_run on public.automations;
create trigger trg_ensure_scheduled_automation_first_run
before insert or update of trigger_type, enabled, next_run_at on public.automations
for each row execute function public.ensure_scheduled_automation_first_run();

update public.automations
set next_run_at = date_trunc('hour', now()) + interval '1 hour', updated_at = now()
where trigger_type in ('schedule','scheduled')
  and enabled = true
  and next_run_at is null;
