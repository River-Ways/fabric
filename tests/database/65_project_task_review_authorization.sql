-- Project task review authorization contract.
-- Run after migrations:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/65_project_task_review_authorization.sql
--
-- This is a catalog-level regression guard. The companion behavioral lifecycle
-- suite in tests/database/04_rls_attack_suite.sql seeds two isolated businesses
-- and exercises the review RPC, direct-write guard, approval, reopen, rework,
-- dependent blockers and mandatory feedback under authenticated role context.
-- Run both suites against a disposable test database after migrations.
DO $project_task_review_contract$
DECLARE
  v_rpc oid := to_regprocedure('public.review_project_task(uuid,text,text)');
  v_trigger oid := to_regprocedure('public.guard_project_task_review_fields()');
  v_reset_trigger oid := to_regprocedure('public.reset_project_task_review_on_reopen()');
  v_rpc_def text;
  v_trigger_def text;
  v_trigger_enabled "char";
BEGIN
  IF v_rpc IS NULL THEN
    RAISE EXCEPTION 'review_project_task(uuid,text,text) is missing';
  END IF;

  IF v_trigger IS NULL THEN
    RAISE EXCEPTION 'guard_project_task_review_fields() is missing';
  END IF;

  IF v_reset_trigger IS NULL THEN
    RAISE EXCEPTION 'reset_project_task_review_on_reopen() is missing';
  END IF;

  IF NOT has_function_privilege('authenticated', v_rpc, 'EXECUTE')
     OR has_function_privilege('anon', v_rpc, 'EXECUTE') THEN
    RAISE EXCEPTION 'review RPC execute grants are not least-privilege';
  END IF;

  SELECT pg_get_functiondef(v_rpc) INTO v_rpc_def;
  IF position('SECURITY DEFINER' IN upper(v_rpc_def)) = 0
     OR position('SET search_path' IN v_rpc_def) = 0
     OR position('auth.uid()' IN v_rpc_def) = 0
     OR position('get_current_staff' IN v_rpc_def) = 0
     OR position('has_business_role' IN v_rpc_def) > 0
     OR position('reviewed_by' IN v_rpc_def) = 0
     OR position('reviewed_at' IN v_rpc_def) = 0
     OR position('needs_rework' IN v_rpc_def) = 0
     OR position('satisfied = false' IN lower(v_rpc_def)) = 0
     OR position('FOR UPDATE' IN upper(v_rpc_def)) = 0 THEN
    RAISE EXCEPTION 'review RPC is missing explicit active-role authorization, reviewer attribution, locking or blocker guarantees';
  END IF;

  SELECT pg_get_functiondef(v_trigger) INTO v_trigger_def;
  IF position('get_current_staff' IN v_trigger_def) = 0
     OR position('has_business_role' IN v_trigger_def) > 0
     OR position('owner' IN v_trigger_def) = 0
     OR position('admin' IN v_trigger_def) = 0
     OR position('manager' IN v_trigger_def) = 0
     OR position('team_lead' IN v_trigger_def) = 0 THEN
    RAISE EXCEPTION 'review field trigger is missing its explicit active reviewer-role guard';
  END IF;

  SELECT t.tgenabled
    INTO v_trigger_enabled
    FROM pg_trigger AS t
   WHERE t.tgrelid = 'public.tasks'::regclass
     AND t.tgname = 'trg_guard_project_task_review_fields'
     AND NOT t.tgisinternal;

  IF v_trigger_enabled IS DISTINCT FROM 'O' THEN
    RAISE EXCEPTION 'task review field guard trigger is missing or not enabled';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger AS t
     WHERE t.tgrelid = 'public.tasks'::regclass
       AND t.tgname = 'trg_reset_project_task_review_on_reopen'
       AND NOT t.tgisinternal
       AND t.tgenabled = 'O'
  ) THEN
    RAISE EXCEPTION 'task review reset-on-reopen trigger is missing or disabled';
  END IF;

  SELECT pg_get_functiondef(v_reset_trigger) INTO v_trigger_def;
  IF position('OLD.status' IN v_trigger_def) = 0
     OR position('NEW.status' IN v_trigger_def) = 0
     OR position('review_status' IN v_trigger_def) = 0
     OR position('IS NOT DISTINCT FROM OLD.review_status' IN upper(v_trigger_def)) = 0
     OR position('IS NOT DISTINCT FROM OLD.REVIEW_COMMENT' IN upper(v_trigger_def)) = 0
     OR position('IS NOT DISTINCT FROM OLD.REVIEWED_BY' IN upper(v_trigger_def)) = 0
     OR position('IS NOT DISTINCT FROM OLD.REVIEWED_AT' IN upper(v_trigger_def)) = 0
     OR position('reviewed_by' IN v_trigger_def) = 0
     OR position('reviewed_at' IN v_trigger_def) = 0 THEN
    RAISE EXCEPTION 'review reset trigger does not clear stale review metadata when reopening completed work';
  END IF;

  RAISE NOTICE 'ok: task review RPC, reviewer guard and reset-on-reopen trigger contracts are installed';
END
$project_task_review_contract$;
