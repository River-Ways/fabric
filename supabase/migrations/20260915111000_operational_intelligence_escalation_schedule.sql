do $_$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    begin
      perform cron.unschedule(jobid) from cron.job where jobname = 'avenize-operational-intelligence-escalations';
    exception when others then
      null;
    end;
    perform cron.schedule('avenize-operational-intelligence-escalations','*/10 * * * *','select public.run_operational_intelligence_escalations();');
  end if;
exception when others then
  raise notice 'Operational intelligence cron registration skipped: %', sqlerrm;
end $_$;
