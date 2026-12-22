-- Retire grant_business_plan.
--
-- It maintained legacy plan state (businesses.plan), never provisioned
-- business_entitlements, inserted into plan_payments - a relation no migration
-- ever created - and has no application caller. Operator-dependency check
-- found no runbook, no scheduled job and no workflow reference; execution was
-- already reduced to service_role by zz_rpc_tenant_guards_closure.
--
-- The canonical path is business_subscriptions -> sync_entitlement_from_subscription
-- -> business_entitlements. plan_payments is deliberately NOT created: that
-- would add a fourth plan-state store to satisfy a dead function.
DROP FUNCTION IF EXISTS public.grant_business_plan(uuid, text, text, numeric, text, text, uuid);

DO $guard$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public' AND p.proname = 'grant_business_plan'
  ) THEN
    RAISE EXCEPTION 'grant_business_plan still exists after retirement';
  END IF;
  RAISE NOTICE 'ok: grant_business_plan retired; plan_payments not created';
END $guard$;
