-- Verify the automation run state contract matches every executor lifecycle state.
-- Safe to run after all migrations on a disposable CI database.
DO $test$
DECLARE
  v_definitions text;
BEGIN
  SELECT string_agg(pg_get_constraintdef(c.oid), ' ')
    INTO v_definitions
  FROM pg_constraint c
  WHERE c.conrelid = 'public.automation_runs'::regclass
    AND c.contype = 'c'
    AND pg_get_constraintdef(c.oid) ~* E'\\mstatus\\M';

  IF v_definitions IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: automation_runs status CHECK constraint missing';
  END IF;

  IF position('running' IN lower(v_definitions)) = 0
     OR position('success' IN lower(v_definitions)) = 0
     OR position('failed' IN lower(v_definitions)) = 0
     OR position('skipped' IN lower(v_definitions)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: automation_runs status CHECK excludes executor lifecycle states: %', v_definitions;
  END IF;

  RAISE NOTICE 'PASS: automation_runs accepts running, success, failed and skipped';
END
$test$;
