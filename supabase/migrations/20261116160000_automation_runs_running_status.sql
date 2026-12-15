-- Keep the persisted automation run state contract aligned with the executor.
-- The executor claims a run as 'running' before dispatch and later writes a
-- terminal state. The original 007_automations.sql check omitted that state.
BEGIN;

ALTER TABLE public.automation_runs
  DROP CONSTRAINT IF EXISTS automation_runs_status_check;

ALTER TABLE public.automation_runs
  ADD CONSTRAINT automation_runs_status_check
  CHECK (status IN ('running', 'success', 'failed', 'skipped'))
  NOT VALID;

ALTER TABLE public.automation_runs
  VALIDATE CONSTRAINT automation_runs_status_check;

COMMIT;
