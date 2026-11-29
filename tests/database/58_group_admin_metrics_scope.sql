-- The final metrics RPC definition must use the canonical business-access
-- helper. Earlier definitions are superseded by zzz closure migrations.
DO $$
DECLARE
  v_metrics TEXT := pg_get_functiondef('public.current_metrics(uuid)'::regprocedure);
  v_diagnose TEXT := pg_get_functiondef('public.diagnose_business(uuid)'::regprocedure);
  v_events TEXT := pg_get_functiondef('public.get_events_in_range(uuid,timestamp with time zone,timestamp with time zone)'::regprocedure);
  v_org_chart TEXT := pg_get_functiondef('public.get_org_chart(uuid)'::regprocedure);
  v_membership TEXT := pg_get_functiondef('public.is_business_member(uuid)'::regprocedure);
BEGIN
  IF position('get_current_accessible_businesses()' IN v_membership) = 0 THEN
    RAISE EXCEPTION 'FAIL: canonical business membership helper no longer includes organization-level accessible businesses';
  END IF;
  IF position('public.is_business_member(p_business_id)' IN v_metrics) = 0 THEN
    RAISE EXCEPTION 'FAIL: final current_metrics definition excludes organization-level business access';
  END IF;
  IF position('public.is_business_member(p_business_id)' IN v_diagnose) = 0 THEN
    RAISE EXCEPTION 'FAIL: diagnose_business does not use canonical business authorization';
  END IF;
  IF position('get_current_staff() cs WHERE cs.business_id = p_business_id' IN v_metrics) > 0 THEN
    RAISE EXCEPTION 'FAIL: current_metrics retains the direct-staff-only tenant guard';
  END IF;
  IF position('public.is_business_member(p_business_id)' IN v_events) = 0
     OR position('get_current_staff() cs WHERE cs.business_id = p_business_id' IN v_events) > 0 THEN
    RAISE EXCEPTION 'FAIL: calendar event range read excludes organization-level accessible businesses';
  END IF;
  IF position('public.is_business_member(p_business_id)' IN v_org_chart) = 0
     OR position('get_current_staff() cs WHERE cs.business_id = p_business_id' IN v_org_chart) > 0 THEN
    RAISE EXCEPTION 'FAIL: organization chart read excludes organization-level accessible businesses';
  END IF;
  IF position('COALESCE(s.is_active, s.active, true)' IN v_org_chart) = 0 THEN
    RAISE EXCEPTION 'FAIL: organization chart hides legacy nullable-active staff';
  END IF;
END
$$;
