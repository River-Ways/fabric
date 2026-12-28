-- Project task review authorization contract.
-- Run after migrations:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/65_project_task_review_authorization.sql
--
-- This is a catalog-level regression guard. Runtime cross-tenant behavior still
-- requires the isolated two-business journey in the preview environment.
DO $project_task_review_contract$
DECLARE
  v_rpc oid := to_regprocedure('public.review_project_task(uuid,text,text)');
  v_trigger oid := to_regprocedure('public.guard_project_task_review_fields()');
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

  RAISE NOTICE 'ok: project task review RPC and reviewer trigger are installed with explicit active-role authorization contracts';
END
$project_task_review_contract$;
