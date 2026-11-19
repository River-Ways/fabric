-- Close tenant authorization and default-PUBLIC execute access for canonical Intelligence Hub RPCs.

-- Preserve canonical calculations. Reject anon and cross-business callers.

CREATE OR REPLACE FUNCTION public.capacity_intelligence(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_headcount INTEGER; v_open_tasks INTEGER; v_overdue INTEGER;
  v_tasks_per_person NUMERIC; v_overload BOOLEAN;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  SELECT count(*) INTO v_headcount FROM staff WHERE business_id = p_business_id;
  SELECT count(*) FILTER (WHERE status IN ('todo','in_progress')),
         count(*) FILTER (WHERE status IN ('todo','in_progress') AND due_date < CURRENT_DATE)
  INTO v_open_tasks, v_overdue
  FROM tasks WHERE business_id = p_business_id;
  v_tasks_per_person := CASE WHEN v_headcount = 0 THEN 0 ELSE v_open_tasks::NUMERIC / v_headcount END;
  v_overload := v_tasks_per_person > 10 OR v_overdue > v_headcount;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'headcount', v_headcount,
      'open_tasks', v_open_tasks,
      'overdue_tasks', v_overdue,
      'tasks_per_person', round(v_tasks_per_person::numeric,1),
      'overloaded', v_overload
    ),
    'constraint', CASE WHEN v_overload THEN 'people_capacity' ELSE 'none' END,
    'recommendation', CASE WHEN v_overload THEN 'Consider hiring, outsourcing, or reprioritizing work.' ELSE 'Capacity is balanced.' END,
    'type','INFERENCE'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.capacity_intelligence(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.capacity_intelligence(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.capacity_intelligence(p_business_id UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.process_bottleneck_intelligence(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_stages JSONB; v_slowest TEXT; v_max_days NUMERIC;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  -- Average age of open tasks per status = how long work waits at a stage.
  SELECT jsonb_object_agg(status, round(avg_days::numeric,1))
  INTO v_stages
  FROM (
    SELECT status, avg(extract(epoch from (now()-created_at))/86400) AS avg_days
    FROM tasks WHERE business_id = p_business_id AND status IN ('todo','in_progress')
    GROUP BY status
  ) t;
  IF v_stages IS NULL THEN v_stages := '{}'::JSONB; END IF;

  SELECT status, days INTO v_slowest, v_max_days FROM (
    SELECT status, avg(extract(epoch from (now()-created_at))/86400) AS days
    FROM tasks WHERE business_id = p_business_id AND status IN ('todo','in_progress')
    GROUP BY status ORDER BY days DESC LIMIT 1
  ) t;

  RETURN jsonb_build_object(
    'stage_avg_days', v_stages,
    'bottleneck_stage', v_slowest,
    'bottleneck_days', round(coalesce(v_max_days,0)::numeric,1),
    'recommendation', CASE WHEN v_max_days > 7
      THEN CONCAT('Work is stalling in ', v_slowest, ' — review handoffs or staffing.')
      ELSE 'No significant bottleneck detected.' END,
    'type','INFERENCE'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.process_bottleneck_intelligence(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.process_bottleneck_intelligence(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.process_bottleneck_intelligence(p_business_id UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.risk_anomaly_intelligence(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_dup_invoices JSONB; v_concentration JSONB; v_anomalies JSONB;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  -- Duplicate invoice amounts (same total, same contact, within 30 days).
  SELECT COALESCE(jsonb_agg(jsonb_build_object('total', total, 'contact_id', contact_id, 'count', cnt)), '[]'::JSONB)
  INTO v_dup_invoices
  FROM (
    SELECT total, contact_id, count(*) AS cnt
    FROM invoices WHERE business_id = p_business_id
    GROUP BY total, contact_id HAVING count(*) > 1
  ) d;

  -- Customer concentration: any single contact > 50% of billed revenue.
  SELECT COALESCE(jsonb_agg(jsonb_build_object('contact_id', contact_id, 'share_pct', round(share*100,1))), '[]'::JSONB)
  INTO v_concentration
  FROM (
    SELECT contact_id, sum(total) / NULLIF(sum(sum(total)) OVER (), 0) AS share
    FROM invoices WHERE business_id = p_business_id AND contact_id IS NOT NULL
    GROUP BY contact_id
  ) c WHERE share > 0.5;

  v_anomalies := jsonb_build_array();
  IF jsonb_array_length(v_dup_invoices) > 0 THEN
    v_anomalies := v_anomalies || jsonb_build_object('type','duplicate_invoice_amounts','detail',v_dup_invoices,'severity','warning');
  END IF;
  IF jsonb_array_length(v_concentration) > 0 THEN
    v_anomalies := v_anomalies || jsonb_build_object('type','customer_concentration','detail',v_concentration,'severity','warning');
  END IF;

  RETURN jsonb_build_object(
    'anomalies', v_anomalies,
    'count', jsonb_array_length(v_anomalies),
    'note', 'Patterns flagged for investigation only; not accusations of wrongdoing.',
    'type','INFERENCE'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.risk_anomaly_intelligence(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.risk_anomaly_intelligence(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.risk_anomaly_intelligence(p_business_id UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.revenue_forecast(p_business_id UUID, p_horizon_months INTEGER DEFAULT 3)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_collected NUMERIC; v_receivables NUMERIC; v_proj NUMERIC; v_months INTEGER;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  SELECT COALESCE(sum(CASE WHEN status='paid' THEN total END),0),
         COALESCE(sum(CASE WHEN status IN ('sent','overdue') THEN total END),0),
         count(*) FILTER (WHERE status='paid')
  INTO v_collected, v_receivables, v_months
  FROM invoices WHERE business_id = p_business_id;

  v_proj := (v_collected / NULLIF(greatest(v_months,1),0)) * p_horizon_months;
  RETURN jsonb_build_object(
    'monthly_avg_collected', round((v_collected / NULLIF(greatest(v_months,1),0))::numeric,0),
    'projected_next_months', round(v_proj::numeric,0),
    'horizon_months', p_horizon_months,
    'receivables_in_flight', v_receivables,
    'assumptions', jsonb_build_array('linear projection of historical collection','no seasonality modeled','no growth assumed'),
    'confidence', CASE WHEN v_months >= 3 THEN 0.7 WHEN v_months >= 1 THEN 0.4 ELSE 0.2 END,
    'type','ESTIMATE'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.revenue_forecast(p_business_id UUID, p_horizon_months INTEGER DEFAULT 3) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.revenue_forecast(p_business_id UUID, p_horizon_months INTEGER DEFAULT 3) FROM anon;

GRANT EXECUTE ON FUNCTION public.revenue_forecast(p_business_id UUID, p_horizon_months INTEGER DEFAULT 3) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.early_warnings(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_warnings JSONB := '[]'::JSONB; v_overdue NUMERIC; v_low_stock INTEGER;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  SELECT COALESCE(sum(CASE WHEN status='overdue' THEN total END),0)
  INTO v_overdue FROM invoices WHERE business_id = p_business_id;
  IF v_overdue > 0 THEN
    v_warnings := v_warnings || jsonb_build_object('signal','receivable_aging','value',v_overdue,'severity','warning','note','Overdue receivables growing');
  END IF;
  SELECT count(*) INTO v_low_stock FROM products
  WHERE business_id = p_business_id AND stock <= COALESCE(low_stock_threshold,0);
  IF v_low_stock > 0 THEN
    v_warnings := v_warnings || jsonb_build_object('signal','inventory_shortage','value',v_low_stock,'severity','warning','note','Items at/below reorder');
  END IF;
  RETURN jsonb_build_object('warnings', v_warnings, 'count', jsonb_array_length(v_warnings), 'type','INFERENCE');
END;
$function$;

REVOKE ALL ON FUNCTION public.early_warnings(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.early_warnings(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.early_warnings(p_business_id UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.opportunity_intelligence(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_dormant INTEGER; v_opps JSONB := '[]'::JSONB;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  SELECT count(DISTINCT contact_id) INTO v_dormant
  FROM invoices WHERE business_id = p_business_id AND contact_id IS NOT NULL
    AND contact_id NOT IN (
      SELECT DISTINCT contact_id FROM invoices
      WHERE business_id = p_business_id AND created_at > now() - interval '90 days'
    );
  IF v_dormant > 0 THEN
    v_opps := v_opps || jsonb_build_object('type','dormant_customers','count',v_dormant,'action','Reactivation outreach');
  END IF;
  RETURN jsonb_build_object('opportunities', v_opps, 'count', jsonb_array_length(v_opps), 'type','INFERENCE');
END;
$function$;

REVOKE ALL ON FUNCTION public.opportunity_intelligence(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.opportunity_intelligence(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.opportunity_intelligence(p_business_id UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.strategic_alignment(p_business_id UUID)
RETURNS JSONB
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_total INTEGER; v_underfunded INTEGER; v_list JSONB;
BEGIN

  IF COALESCE(
       NULLIF(current_setting('request.jwt.claims', true), ''),
       '{}'
     )::jsonb->>'role' IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1 FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;


  SELECT count(*), count(*) FILTER (WHERE allocated_resources = '{}'::JSONB)
  INTO v_total, v_underfunded
  FROM strategic_objectives WHERE business_id = p_business_id AND level = 'objective' AND status='active';
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id',id,'title',title,'level',level,'has_resources', allocated_resources <> '{}'::JSONB)), '[]'::JSONB)
  INTO v_list FROM strategic_objectives WHERE business_id = p_business_id AND status='active' ORDER BY level, created_at;
  RETURN jsonb_build_object(
    'objectives_total', v_total,
    'underfunded', v_underfunded,
    'misalignment_detected', v_underfunded > 0,
    'note', CASE WHEN v_underfunded > 0
      THEN CONCAT(v_underfunded, ' active objective(s) have no allocated resources — possible strategic misalignment.')
      ELSE 'Active objectives appear resourced.' END,
    'objectives', v_list,
    'type','INFERENCE'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.strategic_alignment(p_business_id UUID) FROM PUBLIC;

REVOKE ALL ON FUNCTION public.strategic_alignment(p_business_id UUID) FROM anon;

GRANT EXECUTE ON FUNCTION public.strategic_alignment(p_business_id UUID) TO authenticated, service_role;
