-- Verify the automation run state contract matches the executor lifecycle.
-- Safe to run after all migrations on a disposable CI database.
DO $test$
DECLARE
  v_constraint text;
  v_definition text;
BEGIN
  SELECT c.conname, pg_get_constraintdef(c.oid)
    INTO v_constraint, v_definition
  FROM pg_constraint c
  WHERE c.conrelid = 'public.automation_runs'::regclass
    AND c.contype = 'c'
    AND pg_get_constraintdef(c.oid) ILIKE '%status%'
  ORDER BY c.conname
  LIMIT 1;

  IF v_constraint IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: automation_runs status CHECK constraint missing';
  END IF;

  IF position('running' IN v_definition) = 0
     OR position('success' IN v_definition) = 0
     OR position('failed' IN v_definition) = 0
     OR position('skipped' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: automation_runs status CHECK excludes executor lifecycle states: %', v_definition;
  END IF;

  RAISE NOTICE 'PASS: automation_runs accepts running, success, failed and skipped';
END
$test$;
