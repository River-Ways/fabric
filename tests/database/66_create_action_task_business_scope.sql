-- Regression contract: create_action_task must resolve the actor in the
-- business that owns the requested meeting action, not an arbitrary membership.
BEGIN;

DO $contract$
DECLARE
  v_definition text;
  v_action_lookup integer;
  v_actor_lookup integer;
  v_business_scope integer;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_action_task(uuid,text,uuid,date,text)'::regprocedure
  ) INTO v_definition;

  v_action_lookup := position(
    'FROM public.meeting_actions' IN v_definition
  );
  v_actor_lookup := position(
    'FROM public.staff s' IN v_definition
  );
  v_business_scope := position(
    's.business_id = v_action.business_id' IN v_definition
  );

  IF v_action_lookup = 0 OR v_actor_lookup = 0 OR v_business_scope = 0
     OR v_action_lookup >= v_actor_lookup THEN
    RAISE EXCEPTION
      'TEST FAIL: create_action_task must resolve meeting action before business-scoped actor';
  END IF;

  IF position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.is_active IS TRUE' IN v_definition) = 0
     OR position('s.active IS TRUE' IN v_definition) = 0
     OR position('AND s.is_active IS TRUE' IN v_definition) = 0
     OR position('AND s.active IS TRUE' IN v_definition) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: create_action_task retains arbitrary unscoped membership selection';
  END IF;

  RAISE NOTICE
    'PASS: create_action_task derives tenant from action and scopes actor membership';
END
$contract$;

ROLLBACK;
