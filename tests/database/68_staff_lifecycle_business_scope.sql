-- Staff lifecycle RPCs must resolve the target row before the actor membership,
-- then authorize only within the target's business.
BEGIN;

DO $lifecycle_contract$
DECLARE
  v_deactivate text;
  v_reactivate text;
BEGIN
  SELECT pg_get_functiondef(
    'public.deactivate_staff(uuid,text)'::regprocedure
  ) INTO v_deactivate;
  SELECT pg_get_functiondef(
    'public.reactivate_staff(uuid)'::regprocedure
  ) INTO v_reactivate;

  IF position('WHERE id = p_staff_id' IN v_deactivate) = 0
     OR position('FROM public.staff s' IN v_deactivate) = 0
     OR position('s.business_id = v_target.business_id' IN v_deactivate) = 0
     OR position('s.user_id = auth.uid()' IN v_deactivate) = 0
     OR position('s.is_active IS TRUE' IN v_deactivate) = 0
     OR position('s.active IS TRUE' IN v_deactivate) = 0
     OR position('WHERE id = p_staff_id' IN v_reactivate) = 0
     OR position('FROM public.staff s' IN v_reactivate) = 0
     OR position('s.business_id = v_target.business_id' IN v_reactivate) = 0
     OR position('s.user_id = auth.uid()' IN v_reactivate) = 0
     OR position('s.is_active IS TRUE' IN v_reactivate) = 0
     OR position('s.active IS TRUE' IN v_reactivate) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: staff lifecycle actor lookup is not scoped to the target business';
  END IF;

  IF position('FROM public.get_current_staff()' IN v_deactivate) > 0
     OR position('FROM public.get_current_staff()' IN v_reactivate) > 0
     OR position('COALESCE(s.' IN v_deactivate) > 0
     OR position('COALESCE(s.' IN v_reactivate) > 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: staff lifecycle RPC retains arbitrary caller membership selection';
  END IF;

  IF position('v_actor.role IS NULL' IN v_deactivate) = 0
     OR position('v_actor.role IS NULL' IN v_reactivate) = 0
     OR position('v_target.role IS NULL' IN v_deactivate) = 0
     OR position('v_target.role IS NULL' IN v_reactivate) = 0
     OR position('Cannot deactivate yourself' IN v_deactivate) = 0
     OR position('Only an owner may reactivate an admin' IN v_reactivate) = 0
     OR position('Manager cannot reactivate this staff member' IN v_reactivate) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: staff lifecycle role and self-action protections were not preserved';
  END IF;

  RAISE NOTICE
    'PASS: deactivate/reactivate actor authority is scoped to target business';
END
$lifecycle_contract$;

ROLLBACK;
