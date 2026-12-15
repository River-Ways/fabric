-- Keep the automation run database contract aligned with the executor.
-- The executor inserts a running row before dispatch and transitions it to a
-- terminal state. Preserve existing terminal states and historical rows.
DO $migration$
DECLARE
  v_constraint text;
BEGIN
  SELECT c.conname INTO v_constraint
  FROM pg_constraint c
  WHERE c.conrelid = 'public.automation_runs'::regclass
    AND c.contype = 'c'
    AND pg_get_constraintdef(c.oid) ILIKE '%status%'
  ORDER BY c.conname
  LIMIT 1;

  IF v_constraint IS NULL THEN
    RAISE EXCEPTION 'Expected automation_runs status CHECK constraint was not found';
  END IF;

  EXECUTE format('ALTER TABLE public.automation_runs DROP CONSTRAINT %I', v_constraint);
  ALTER TABLE public.automation_runs
    ADD CONSTRAINT automation_runs_status_check
    CHECK (status IN ('running', 'success', 'failed', 'skipped')) NOT VALID;
  ALTER TABLE public.automation_runs
    VALIDATE CONSTRAINT automation_runs_status_check;
END
$migration$;
