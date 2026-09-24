-- Feature flag resolver expects rollout_percentage for deterministic rollout.
alter table public.feature_flags
  add column if not exists rollout_percentage integer not null default 100;
alter table public.feature_flags
  drop constraint if exists feature_flags_rollout_percentage_check;
alter table public.feature_flags
  add constraint feature_flags_rollout_percentage_check
  check (rollout_percentage between 0 and 100);
update public.feature_flags
set rollout_percentage=100
where key='automations';