-- Remove the duplicate scheduler introduced by the governed workflow API.
-- The existing reusable-processes cron invokes run_scheduled_workflows(),
-- which uses the canonical workflow executor and retry path.
do $$
begin
  if exists (select 1 from cron.job where jobname='avenize-process-due-workflows') then
    perform cron.unschedule('avenize-process-due-workflows');
  end if;
end $$;
