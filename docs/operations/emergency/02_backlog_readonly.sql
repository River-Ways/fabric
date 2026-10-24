-- 02_backlog_readonly.sql — READ-ONLY assessment of the account-deletion backlog.
--
-- The scheduler could never authenticate, so any request created since the
-- schedule was introduced may still be unprocessed. This query reports the
-- backlog. It does NOT process, approve, delete or modify anything, and must
-- not be used to trigger processing without explicit owner approval.
--
-- Run as the restricted inspection role.

\echo '=== A. Backlog by status (requests that may have stalled) ==='
select status,
       count(*)                                   as requests,
       min(requested_at)                          as oldest,
       max(requested_at)                          as newest,
       max(now() - requested_at)                  as longest_wait
from public.account_deletion_requests
group by status
order by requests desc;

\echo '=== B. Unprocessed requests (no processed_at), oldest first ==='
select id,
       requested_at,
       now() - requested_at as waiting,
       coalesce(scope::text, '(none)') as scope,
       case when reason is null or reason = '' then '(none)' else 'provided' end as reason_present
from public.account_deletion_requests
where processed_at is null
order by requested_at
limit 50;

\echo '=== C. Retention obligation check: unprocessed vs. retention policy ==='
select count(*) filter (where processed_at is null)                        as unprocessed,
       count(*) filter (where processed_at is null and requested_at < now() - interval '30 days') as older_than_30d,
       count(*) filter (where processed_at is null and requested_at < now() - interval '90 days') as older_than_90d
from public.account_deletion_requests;

\echo '=== D. Was the scheduler ever firing? (schedule presence only) ==='
-- cron.job and net._http_response are resolved at parse time, so a WHERE guard
-- cannot protect them: the relation must exist to parse the statement at all.
-- Dynamic SQL keeps this file runnable on a bare Postgres, where the extension
-- is absent, without turning that absence into a spurious error.
do $probe$
declare
  r record;
begin
  if to_regclass('cron.job') is null then
    raise notice 'D: pg_cron absent — the schedule cannot be read from this database';
  else
    for r in execute $q$
      select jobname, schedule, active
      from cron.job
      where jobname ilike '%deletion%' or command ilike '%account-deletion%'
    $q$ loop
      raise notice 'D: job=% schedule=% active=%', r.jobname, r.schedule, r.active;
    end loop;
  end if;
end
$probe$;

\echo '=== E. Recent scheduler invocations, if pg_net retained them ==='
do $probe$
declare
  r record;
  n int := 0;
begin
  if to_regclass('net._http_response') is null then
    raise notice 'E: pg_net absent — no retained scheduler responses to read';
  else
    for r in execute $q$
      select id, status_code, created from net._http_response order by created desc limit 10
    $q$ loop
      n := n + 1;
      raise notice 'E: id=% status=% at=%', r.id, r.status_code, r.created;
    end loop;
    if n = 0 then raise notice 'E: pg_net present but retained no responses'; end if;
  end if;
end
$probe$;
