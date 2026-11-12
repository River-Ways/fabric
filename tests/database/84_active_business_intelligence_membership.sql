-- Canonical business intelligence RPCs require active membership; internal graph helper is not public.
BEGIN;
DO $active_business_rpc$
DECLARE v_name text; v_def text; v_count integer; r record;
  v_names text[]:=ARRAY['business_relationships','capacity_intelligence','cashflow_forecast_intelligence','continuity_status','convenience_index','current_business_health','current_metrics','data_quality_findings','early_warnings','enforce_approval','financial_health_index','get_events_in_range','intelligence_indexes','monthly_review','observer_snapshot','open_recommendations','process_bottleneck_intelligence','recommendation_effectiveness','revenue_forecast','risk_anomaly_intelligence','risk_summary','run_business_health_audit','run_reconciliation','run_simulation','run_system_health_audit','sales_performance_intelligence','start_approval_protocol','trust_health','compute_business_health','blocked_work','can_approve','check_ai_action_authority','check_separation_of_duties','company_tree','compensation_review_recommendation','data_integrity_scores','get_email_template','has_open_recommendation','impact_analysis_for','is_feature_enabled','issue_recommendation','knowledge_concentration','operational_index','opportunity_intelligence','people_index','persona_conflict_detection','persona_success_metrics_summary','recursive_neighbors','resolve_canonical','route_work','run_agent_guardrail','salary_affordability','sales_index','similar_decisions','sla_breaches','snapshot_config','strategic_alignment','trip_circuit_breaker','trust_index','update_email_template'];
BEGIN
 FOREACH v_name IN ARRAY v_names LOOP
   SELECT count(*) INTO v_count FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname=v_name AND p.prosecdef
     AND pg_get_function_arguments(p.oid) ILIKE '%p_business_id%';
   IF v_count=0 THEN RAISE EXCEPTION 'TEST FAIL: missing SECURITY DEFINER overload for %',v_name; END IF;
   FOR r IN SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
     WHERE n.nspname='public' AND p.proname=v_name AND p.prosecdef
       AND pg_get_function_arguments(p.oid) ILIKE '%p_business_id%'
   LOOP
     v_def:=pg_get_functiondef(r.oid);
     IF position('s.user_id = auth.uid()' IN v_def)=0
       OR position('s.business_id = p_business_id' IN v_def)=0
       OR position('s.is_active IS TRUE' IN v_def)=0
       OR position('s.active IS TRUE' IN v_def)=0
       OR position('SET search_path' IN v_def)=0
       OR position('get_current_staff()' IN v_def)>0 THEN
       RAISE EXCEPTION 'TEST FAIL: %.% lacks strict active business guard',v_name,r.oid::regprocedure;
     END IF;
   END LOOP;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
   WHERE n.nspname='public' AND p.proname='recursive_neighbors'
     AND has_function_privilege('authenticated',p.oid,'EXECUTE')) THEN
   RAISE EXCEPTION 'TEST FAIL: recursive_neighbors remains directly executable by authenticated';
 END IF;
 RAISE NOTICE 'PASS: % business intelligence RPCs require active membership',cardinality(v_names);
END;
$active_business_rpc$;
ROLLBACK;
