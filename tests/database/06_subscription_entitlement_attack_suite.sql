-- RED TEAM REGRESSION — subscription/entitlement mutation boundary
-- Run with a privileged test role. These assertions verify that browser/session
-- roles cannot mutate payment-derived access state.
DO $$
BEGIN
  IF has_table_privilege('authenticated','public.business_entitlements','INSERT')
     OR has_table_privilege('authenticated','public.business_entitlements','UPDATE')
     OR has_table_privilege('authenticated','public.business_entitlements','DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can mutate business_entitlements';
  END IF;

  IF has_table_privilege('anon','public.business_entitlements','SELECT')
     OR has_table_privilege('anon','public.business_entitlements','INSERT')
     OR has_table_privilege('anon','public.business_entitlements','UPDATE')
     OR has_table_privilege('anon','public.business_entitlements','DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon has business_entitlements table access';
  END IF;

  IF NOT has_table_privilege('authenticated','public.business_entitlements','SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost read access to business_entitlements';
  END IF;
END $$;

-- Subscription state is already service-role-only at table policy level; retain
-- this assertion as a regression contract for direct client DML.
DO $$
BEGIN
  IF has_table_privilege('authenticated','public.business_subscriptions','INSERT')
     OR has_table_privilege('authenticated','public.business_subscriptions','UPDATE')
     OR has_table_privilege('authenticated','public.business_subscriptions','DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can mutate business_subscriptions';
  END IF;
END $$;