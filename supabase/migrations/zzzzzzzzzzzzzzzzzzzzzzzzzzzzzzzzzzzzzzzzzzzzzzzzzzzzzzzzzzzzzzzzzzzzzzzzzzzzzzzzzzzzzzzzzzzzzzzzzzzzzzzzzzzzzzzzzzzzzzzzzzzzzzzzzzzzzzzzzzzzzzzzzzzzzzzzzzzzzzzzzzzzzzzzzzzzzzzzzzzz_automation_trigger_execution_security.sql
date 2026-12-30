-- Keep automation trigger handlers able to invoke the private SECURITY DEFINER
-- executor without granting that executor to arbitrary authenticated clients.
--
-- The executor is intentionally service_role-only. The four row-trigger
-- handlers below are the only authenticated write path into it. They therefore
-- run as their owner, validate the originating JWT against NEW.business_id,
-- and are not directly executable through the API.

CREATE OR REPLACE FUNCTION public.automation_trigger_context_allowed(p_business_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_claims jsonb;
  v_role text;
  v_sub text;
  v_is_service_role boolean;
BEGIN
  v_claims := coalesce(
    nullif(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  IF jsonb_typeof(v_claims) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Invalid JWT claims context for automation trigger'
      USING ERRCODE = '42501';
  END IF;

  -- Supabase can expose legacy individual claim settings even when the
  -- aggregate claims object is empty. Never treat an empty aggregate as an
  -- internal call until both role and subject settings have been checked.
  v_role := coalesce(v_claims->>'role', nullif(current_setting('request.jwt.claim.role', true), ''));
  v_sub := coalesce(v_claims->>'sub', nullif(current_setting('request.jwt.claim.sub', true), ''));
  v_is_service_role := coalesce(v_role = 'service_role', false);

  IF v_is_service_role THEN
    RETURN true;
  END IF;

  IF v_claims = '{}'::jsonb AND v_role IS NULL AND v_sub IS NULL THEN
    RETURN true;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
  );
END;
$fn$;

CREATE OR REPLACE FUNCTION public.check_deal_automations()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_automations record;
BEGIN
  IF NOT public.automation_trigger_context_allowed(NEW.business_id) THEN
    RETURN NEW;
  END IF;

  IF NEW.stage IS DISTINCT FROM OLD.stage THEN
    FOR v_automations IN
      SELECT id, trigger_config
      FROM public.automations
      WHERE business_id = NEW.business_id
        AND enabled = true
        AND trigger_type = 'deal_stage_changed'
    LOOP
      IF v_automations.trigger_config->>'to_stage' IS NULL
         OR v_automations.trigger_config->>'to_stage' = NEW.stage THEN
        PERFORM public.execute_automation_action(
          v_automations.id,
          jsonb_build_object(
            'deal_id', NEW.id,
            'deal_title', NEW.title,
            'from_stage', OLD.stage,
            'to_stage', NEW.stage,
            'value', NEW.value,
            'contact_id', NEW.contact_id
          )
        );
      END IF;
    END LOOP;
  END IF;

  IF NEW.stage = 'won' AND OLD.stage IS DISTINCT FROM 'won' THEN
    FOR v_automations IN
      SELECT id FROM public.automations
      WHERE business_id = NEW.business_id
        AND enabled = true
        AND trigger_type = 'deal_won'
    LOOP
      PERFORM public.execute_automation_action(
        v_automations.id,
        jsonb_build_object(
          'deal_id', NEW.id, 'deal_title', NEW.title,
          'value', NEW.value, 'contact_id', NEW.contact_id
        )
      );
    END LOOP;
  END IF;

  IF NEW.stage = 'lost' AND OLD.stage IS DISTINCT FROM 'lost' THEN
    FOR v_automations IN
      SELECT id FROM public.automations
      WHERE business_id = NEW.business_id
        AND enabled = true
        AND trigger_type = 'deal_lost'
    LOOP
      PERFORM public.execute_automation_action(
        v_automations.id,
        jsonb_build_object(
          'deal_id', NEW.id, 'deal_title', NEW.title,
          'value', NEW.value, 'contact_id', NEW.contact_id
        )
      );
    END LOOP;
  END IF;

  RETURN NEW;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.check_invoice_automations()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_automations record;
BEGIN
  IF NOT public.automation_trigger_context_allowed(NEW.business_id) THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    FOR v_automations IN
      SELECT id FROM public.automations
      WHERE business_id = NEW.business_id
        AND enabled = true
        AND trigger_type = 'invoice_created'
    LOOP
      PERFORM public.execute_automation_action(
        v_automations.id,
        jsonb_build_object(
          'invoice_id', NEW.id,
          'client_name', NEW.client_name,
          'total', NEW.total
        )
      );
    END LOOP;
  ELSIF TG_OP = 'UPDATE' THEN
    IF NEW.status = 'paid' AND OLD.status IS DISTINCT FROM 'paid' THEN
      FOR v_automations IN
        SELECT id FROM public.automations
        WHERE business_id = NEW.business_id
          AND enabled = true
          AND trigger_type = 'invoice_paid'
      LOOP
        PERFORM public.execute_automation_action(
          v_automations.id,
          jsonb_build_object(
            'invoice_id', NEW.id,
            'client_name', NEW.client_name,
            'total', NEW.total
          )
        );
      END LOOP;
    END IF;
  END IF;

  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS on_invoice_updated_automation ON public.invoices;
CREATE TRIGGER on_invoice_updated_automation
  AFTER INSERT OR UPDATE ON public.invoices
  FOR EACH ROW
  EXECUTE FUNCTION public.check_invoice_automations();

CREATE OR REPLACE FUNCTION public.check_task_automations()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_automations record;
BEGIN
  IF NOT public.automation_trigger_context_allowed(NEW.business_id) THEN
    RETURN NEW;
  END IF;

  IF NEW.status = 'done' AND OLD.status IS DISTINCT FROM 'done' THEN
    FOR v_automations IN
      SELECT id FROM public.automations
      WHERE business_id = NEW.business_id
        AND enabled = true
        AND trigger_type = 'task_completed'
    LOOP
      PERFORM public.execute_automation_action(
        v_automations.id,
        jsonb_build_object('task_id', NEW.id, 'title', NEW.title)
      );
    END LOOP;
  END IF;

  RETURN NEW;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.check_staff_automations()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_automations record;
BEGIN
  IF NOT public.automation_trigger_context_allowed(NEW.business_id) THEN
    RETURN NEW;
  END IF;

  FOR v_automations IN
    SELECT id FROM public.automations
    WHERE business_id = NEW.business_id
      AND enabled = true
      AND trigger_type = 'staff_joined'
  LOOP
    PERFORM public.execute_automation_action(
      v_automations.id,
      jsonb_build_object(
        'staff_id', NEW.id,
        'staff_name', NEW.full_name,
        'role', NEW.role
      )
    );
  END LOOP;

  RETURN NEW;
END;
$fn$;

REVOKE ALL ON FUNCTION public.automation_trigger_context_allowed(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.automation_trigger_context_allowed(uuid)
  TO service_role;

REVOKE ALL ON FUNCTION public.check_deal_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_deal_automations()
  TO service_role;

REVOKE ALL ON FUNCTION public.check_invoice_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_invoice_automations()
  TO service_role;

REVOKE ALL ON FUNCTION public.check_task_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_task_automations()
  TO service_role;

REVOKE ALL ON FUNCTION public.check_staff_automations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_staff_automations()
  TO service_role;

DO $verify$
DECLARE
  v_signature regprocedure;
  v_name text;
  v_is_definer boolean;
  v_config text[];
BEGIN
  IF NOT has_function_privilege(
    'service_role',
    'public.execute_automation_action(uuid,jsonb)'::regprocedure,
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'service_role must retain automation executor access';
  END IF;
  IF has_function_privilege(
    'authenticated',
    'public.execute_automation_action(uuid,jsonb)'::regprocedure,
    'EXECUTE'
  ) OR has_function_privilege(
    'anon',
    'public.execute_automation_action(uuid,jsonb)'::regprocedure,
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'automation executor must remain unavailable to API roles';
  END IF;

  v_signature := 'public.automation_trigger_context_allowed(uuid)'::regprocedure;
  SELECT prosecdef, proconfig INTO v_is_definer, v_config
  FROM pg_proc WHERE oid = v_signature;
  IF NOT v_is_definer
     OR NOT coalesce(v_config @> ARRAY['search_path=public, pg_temp'], false) THEN
    RAISE EXCEPTION 'automation trigger context helper must be SECURITY DEFINER with pinned search_path';
  END IF;
  IF has_function_privilege('anon', v_signature, 'EXECUTE')
     OR has_function_privilege('authenticated', v_signature, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'automation trigger context helper ACL is incorrect';
  END IF;
  IF position('jsonb_typeof(v_claims) IS DISTINCT FROM ''object''' in pg_get_functiondef(v_signature)) = 0
     OR position('coalesce(v_claims->>''role'' = ''service_role'', false)' in pg_get_functiondef(v_signature)) = 0
     OR position('get_current_staff()' in pg_get_functiondef(v_signature)) = 0
     OR position('request.jwt.claim.role' in pg_get_functiondef(v_signature)) = 0
     OR position('request.jwt.claim.sub' in pg_get_functiondef(v_signature)) = 0 THEN
    RAISE EXCEPTION 'automation trigger context helper is missing fail-closed membership checks';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.deals'::regclass
      AND tgname = 'on_deal_updated_automation'
      AND NOT tgisinternal
      AND tgfoid = 'public.check_deal_automations()'::regprocedure
  ) THEN
    RAISE EXCEPTION 'deal automation trigger is not attached to its guarded handler';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.invoices'::regclass
      AND tgname = 'on_invoice_updated_automation'
      AND NOT tgisinternal
      AND tgfoid = 'public.check_invoice_automations()'::regprocedure
      AND (tgtype & 4) = 4
      AND (tgtype & 16) = 16
  ) THEN
    RAISE EXCEPTION 'invoice automation trigger must cover INSERT and UPDATE';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.tasks'::regclass
      AND tgname = 'on_task_updated_automation'
      AND NOT tgisinternal
      AND tgfoid = 'public.check_task_automations()'::regprocedure
  ) THEN
    RAISE EXCEPTION 'task automation trigger is not attached to its guarded handler';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'public.staff'::regclass
      AND tgname = 'on_staff_created_automation'
      AND NOT tgisinternal
      AND tgfoid = 'public.check_staff_automations()'::regprocedure
  ) THEN
    RAISE EXCEPTION 'staff automation trigger is not attached to its guarded handler';
  END IF;

  FOREACH v_name IN ARRAY ARRAY[
    'check_deal_automations',
    'check_invoice_automations',
    'check_task_automations',
    'check_staff_automations'
  ]
  LOOP
    v_signature := to_regprocedure(format('public.%I()', v_name));
    IF v_signature IS NULL THEN
      RAISE EXCEPTION 'Required automation trigger handler % is missing', v_name;
    END IF;
    SELECT prosecdef, proconfig INTO v_is_definer, v_config
    FROM pg_proc WHERE oid = v_signature;
    IF NOT v_is_definer THEN
      RAISE EXCEPTION 'Automation trigger handler % must be SECURITY DEFINER', v_name;
    END IF;
    IF has_function_privilege('anon', v_signature, 'EXECUTE')
       OR has_function_privilege('authenticated', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'Automation trigger handler % must not be directly executable by API roles', v_name;
    END IF;
    IF NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'service_role must retain automation trigger handler % access', v_name;
    END IF;
    IF NOT coalesce(v_config @> ARRAY['search_path=public, pg_temp'], false) THEN
      RAISE EXCEPTION 'Automation trigger handler % must pin search_path', v_name;
    END IF;
    IF position('automation_trigger_context_allowed(NEW.business_id)' in pg_get_functiondef(v_signature)) = 0 THEN
      RAISE EXCEPTION 'Automation trigger handler % is missing its business-context guard', v_name;
    END IF;
    IF position('public.execute_automation_action(' in pg_get_functiondef(v_signature)) = 0 THEN
      RAISE EXCEPTION 'Automation trigger handler % is no longer invoking the private executor', v_name;
    END IF;
  END LOOP;
END;
$verify$;
