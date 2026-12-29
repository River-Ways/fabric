-- Close the automation scheduled/retry executor ACL boundary.
-- Scheduled sweepers and run-state mutators are internal operations. They must
-- not be callable by authenticated customers or anonymous API clients.
-- Tenant-scoped health/revival RPCs remain authenticated but not anonymous.

ALTER FUNCTION public.execute_due_automations()
  SET search_path = public, extensions, auth, storage, pg_temp;
ALTER FUNCTION public.run_due_automations()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.reprocess_failed_automations()
  SET search_path = public, pg_temp;
ALTER FUNCTION public.mark_automation_run_failed(uuid, text)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.mark_automation_run_success(uuid)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.revive_dead_lettered_automation(uuid)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.automation_health(uuid)
  SET search_path = public, pg_temp;
ALTER FUNCTION public.automation_health_with_dlq(uuid)
  SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.execute_due_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.execute_due_automations() TO service_role;

REVOKE ALL ON FUNCTION public.run_due_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_due_automations() TO service_role;

REVOKE ALL ON FUNCTION public.reprocess_failed_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reprocess_failed_automations() TO service_role;

REVOKE ALL ON FUNCTION public.mark_automation_run_failed(uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_automation_run_failed(uuid, text) TO service_role;

REVOKE ALL ON FUNCTION public.mark_automation_run_success(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_automation_run_success(uuid) TO service_role;

-- These RPCs are intentionally tenant-scoped and remain available to members.
-- Remove the default PUBLIC grant and explicitly preserve authenticated access.
REVOKE ALL ON FUNCTION public.revive_dead_lettered_automation(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revive_dead_lettered_automation(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.automation_health(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.automation_health(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.automation_health_with_dlq(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.automation_health_with_dlq(uuid) TO authenticated, service_role;

DO $automation_executor_acl$
DECLARE
  v_name text;
  v_signature regprocedure;
  v_is_definer boolean;
  v_config text[];
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'public.execute_due_automations()',
    'public.run_due_automations()',
    'public.reprocess_failed_automations()',
    'public.mark_automation_run_failed(uuid,text)',
    'public.mark_automation_run_success(uuid)'
  ] LOOP
    v_signature := to_regprocedure(v_name);
    IF v_signature IS NULL THEN
      RAISE EXCEPTION 'Required internal automation function % is missing', v_name;
    END IF;

    IF has_function_privilege('anon', v_signature, 'EXECUTE')
       OR has_function_privilege('authenticated', v_signature, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'Internal automation function % has an unsafe execute ACL', v_name;
    END IF;

    SELECT prosecdef, proconfig INTO v_is_definer, v_config
    FROM pg_proc WHERE oid = v_signature;
    IF NOT v_is_definer
       OR NOT EXISTS (
         SELECT 1 FROM unnest(coalesce(v_config, ARRAY[]::text[])) AS settings(setting)
         WHERE setting LIKE 'search_path=%'
           AND position('pg_temp' IN setting) > 0
       ) THEN
      RAISE EXCEPTION 'Internal automation function % must be SECURITY DEFINER with pinned search_path', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY[
    'public.revive_dead_lettered_automation(uuid)',
    'public.automation_health(uuid)',
    'public.automation_health_with_dlq(uuid)'
  ] LOOP
    v_signature := to_regprocedure(v_name);
    IF v_signature IS NULL THEN
      RAISE EXCEPTION 'Required tenant-scoped automation RPC % is missing', v_name;
    END IF;

    IF has_function_privilege('anon', v_signature, 'EXECUTE')
       OR NOT has_function_privilege('authenticated', v_signature, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'Tenant-scoped automation RPC % has an unsafe execute ACL', v_name;
    END IF;

    SELECT prosecdef, proconfig INTO v_is_definer, v_config
    FROM pg_proc WHERE oid = v_signature;
    IF NOT v_is_definer
       OR NOT EXISTS (
         SELECT 1 FROM unnest(coalesce(v_config, ARRAY[]::text[])) AS settings(setting)
         WHERE setting LIKE 'search_path=%'
           AND position('pg_temp' IN setting) > 0
       ) THEN
      RAISE EXCEPTION 'Tenant-scoped automation RPC % must be SECURITY DEFINER with pinned search_path', v_name;
    END IF;
  END LOOP;
END;
$automation_executor_acl$;
