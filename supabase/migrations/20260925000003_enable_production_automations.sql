-- Automations are production operational: the execution engine, event dispatch,
-- retry/DLQ and scheduled cron are already live. Do not hide the capability
-- behind a missing feature-flag row.
insert into public.feature_flags(key,name,enabled_for_beta,enabled_globally)
values ('automations','Business Automations',true,true)
on conflict (key) do update
set enabled_for_beta=true, enabled_globally=true
where not (feature_flags.enabled_for_beta is not distinct from (true) and feature_flags.enabled_globally is not distinct from (true));