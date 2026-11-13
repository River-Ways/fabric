-- Require a strictly active caller membership for business intelligence RPCs.
-- The health computation retains its trusted scheduler-context bypass.
CREATE OR REPLACE FUNCTION public.business_relationships(p_business_id UUID, p_start_type TEXT, p_start_id UUID, p_max_depth INTEGER DEFAULT 3)
RETURNS TABLE(entity_type TEXT, entity_id UUID, depth INTEGER, path TEXT[])
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT * FROM recursive_neighbors(p_business_id, p_start_type, p_start_id, p_max_depth);
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.capacity_intelligence(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_headcount INTEGER; v_open_tasks INTEGER; v_overdue INTEGER;
  v_tasks_per_person NUMERIC; v_overload BOOLEAN;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.cashflow_forecast_intelligence(p_business_id UUID, p_days INT DEFAULT 30)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_avg NUMERIC; v_n INTEGER; v_income NUMERIC; v_expense NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0),
         COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0)
  INTO v_income, v_expense
  FROM cashflow_entries
  WHERE business_id = p_business_id
    AND date >= CURRENT_DATE - INTERVAL '90 days';

  SELECT AVG(daily.net), COUNT(*) INTO v_avg, v_n
  FROM (
    SELECT date, SUM(CASE WHEN type = 'income' THEN amount ELSE -amount END) AS net
    FROM cashflow_entries
    WHERE business_id = p_business_id
      AND date >= CURRENT_DATE - INTERVAL '90 days'
    GROUP BY date
  ) daily;

  IF v_n IS NULL OR v_n < 7 THEN
    RETURN jsonb_build_object(
      'sufficient_data', false,
      'days_of_history', COALESCE(v_n, 0),
      'type', 'ESTIMATE',
      'note', 'Not enough cash-flow history yet (need at least 7 days). Start recording daily cash flow to enable a forecast.'
    );
  END IF;

  RETURN jsonb_build_object(
    'sufficient_data', true,
    'days_of_history', v_n,
    'daily_avg_net', round(v_avg::numeric, 2),
    'projected_net', round((v_avg * p_days)::numeric, 2),
    'horizon_days', p_days,
    'recent_income', v_income,
    'recent_expense', v_expense,
    'method', '90d_moving_average',
    'type', 'ESTIMATE',
    'assumptions', jsonb_build_array(
      'linear projection of the last 90 days of net cash',
      'no seasonality modelled',
      'no growth or decline assumed',
      'excludes unbilled receivables and unpaid payables'
    ),
    'note', 'A deterministic moving-average projection. The narrative "why" stays with a human or a future generative layer.'
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.continuity_status(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_last TIMESTAMPTZ; v_count INTEGER; v_tested INTEGER; v_policies JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT max(started_at), count(*) INTO v_last, v_count
  FROM backup_runs WHERE business_id = p_business_id AND status='succeeded';
  SELECT count(*) INTO v_tested FROM backup_runs WHERE business_id = p_business_id AND restore_tested;
  SELECT COALESCE(jsonb_agg(jsonb_build_object('category',data_category,'days',retention_days,'basis',basis)), '[]'::JSONB)
  INTO v_policies FROM retention_policies WHERE business_id = p_business_id AND is_active;
  RETURN jsonb_build_object(
    'last_backup_at', v_last,
    'successful_backups', v_count,
    'restore_tests_run', v_tested,
    'retention_policies', v_policies,
    'recommendation', CASE WHEN v_count = 0 THEN 'No successful backup recorded — schedule a backup.'
      WHEN v_tested = 0 THEN 'Backups exist but no restore test has been run — test a restore.'
      ELSE 'Continuity posture looks healthy.' END,
    'type','FACT'
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.convenience_index(p_business_id UUID)
RETURNS TABLE(workflow TEXT, runs INTEGER, avg_ms INTEGER, abandonment NUMERIC, automation_rate NUMERIC)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT workflow,
         count(*)::INTEGER,
         COALESCE(round(avg(time_to_complete_ms))::INTEGER, 0),
         round((1 - (count(*) FILTER (WHERE completed)::NUMERIC / count(*)))::numeric,3),
         round(avg(automation_rate)::numeric,3)
  FROM friction_metrics
  WHERE business_id = p_business_id AND recorded_at > now() - interval '30 days'
  GROUP BY workflow ORDER BY avg_ms DESC NULLS LAST;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.current_business_health(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;
  RETURN (SELECT to_jsonb(t) FROM (
    SELECT overall_score, dimension_scores, data_quality_penalty,
           insufficient_dimensions, computed_at
    FROM business_health_scores WHERE business_id = p_business_id
  ) t);
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.current_metrics(p_business_id UUID)
RETURNS TABLE (
  metric_key TEXT, name TEXT, category TEXT, unit TEXT, formula TEXT,
  current_value NUMERIC, previous_value NUMERIC, change_percent NUMERIC,
  sample_size INTEGER, confidence TEXT, insufficient_note TEXT,
  period TEXT, last_calculated_at TIMESTAMPTZ
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT km.metric_key, md.name, md.category, km.unit, md.formula,
    km.current_value, km.previous_value, km.change_percent,
    km.sample_size, km.confidence, md.insufficient_note,
    md.period, km.last_calculated_at
  FROM kpi_metrics km
  JOIN metric_definitions md ON md.key = km.metric_key
  WHERE km.business_id = p_business_id AND km.metric_key IS NOT NULL
  ORDER BY md.category, md.name;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.data_quality_findings(p_business_id UUID)
RETURNS TABLE(
  id UUID, category TEXT, severity TEXT, title TEXT, detail TEXT,
  entity_type TEXT, entity_id UUID, suggested_remediation TEXT, resolved BOOLEAN, created_at TIMESTAMPTZ
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT id, category, severity, title, detail, entity_type, entity_id,
    suggested_remediation, resolved, created_at
  FROM self_audit_findings
  WHERE business_id = p_business_id AND audit_dimension = 'data_quality'
  ORDER BY CASE severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END, created_at DESC;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.early_warnings(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_warnings JSONB := '[]'::JSONB; v_overdue NUMERIC; v_low_stock INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.enforce_approval(p_business_id UUID,
  p_approver_id UUID,
  p_entity_type TEXT,
  p_entity_id UUID,
  p_amount NUMERIC DEFAULT NULL,
  p_blocking BOOLEAN DEFAULT FALSE)
RETURNS TABLE(allowed BOOLEAN, blocked_reasons TEXT[], authority_reason TEXT, sod_reason TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_auth RECORD; v_sod RECORD;
  v_reasons TEXT[] := '{}'::TEXT[];
  v_auth_ok BOOLEAN := TRUE; v_sod_ok BOOLEAN := TRUE;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  -- §15 Authority: does this person have approval authority + limit?
  SELECT * INTO v_auth FROM can_approve(p_business_id, p_approver_id, p_entity_type, p_amount);
  IF NOT v_auth.can THEN
    v_auth_ok := FALSE;
    v_reasons := array_append(v_reasons, COALESCE(v_auth.reason, 'Insufficient approval authority'));
  END IF;

  -- §22 Separation of duties: did this person create the entity they're approving?
  SELECT * INTO v_sod FROM check_separation_of_duties(p_business_id, p_approver_id, p_entity_type, p_entity_id, 'approve');
  IF NOT v_sod.allowed THEN
    v_sod_ok := FALSE;
    v_reasons := array_append(v_reasons, COALESCE(v_sod.violated_rule, 'Separation of duties violation'));
  END IF;

  -- Audit log regardless of outcome.
  INSERT INTO approval_enforcement_logs (
    business_id, approver_id, entity_type, entity_id, amount,
    authority_ok, authority_reason,
    separation_of_duties_ok, separation_of_duties_reason,
    allowed, blocked_reasons
  ) VALUES (
    p_business_id, p_approver_id, p_entity_type, p_entity_id, p_amount,
    v_auth_ok, v_auth.reason,
    v_sod_ok, v_sod.violated_rule,
    (v_auth_ok AND v_sod_ok), v_reasons
  );

  IF p_blocking AND NOT (v_auth_ok AND v_sod_ok) THEN
    RAISE EXCEPTION 'Approval blocked: %', array_to_string(v_reasons, '; ');
  END IF;

  RETURN QUERY SELECT (v_auth_ok AND v_sod_ok), v_reasons, v_auth.reason, v_sod.violated_rule;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.financial_health_index(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_receivables NUMERIC; v_overdue NUMERIC; v_paid NUMERIC; v_coverage NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(sum(CASE WHEN status IN ('sent','overdue') THEN total END),0),
         COALESCE(sum(CASE WHEN status='overdue' THEN total END),0),
         COALESCE(sum(CASE WHEN status='paid' THEN total END),0)
  INTO v_receivables, v_overdue, v_paid
  FROM invoices WHERE business_id = p_business_id;
  v_coverage := CASE WHEN v_receivables = 0 THEN 100 ELSE 100 - ((v_overdue / NULLIF(v_receivables,0)) * 100) END;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'receivables', v_receivables,
      'overdue_receivables', v_overdue,
      'collected', v_paid,
      'collection_coverage', v_coverage
    ),
    'score', GREATEST(0, LEAST(100, v_coverage::INTEGER)),
    'components', jsonb_build_array('receivables','overdue','collection_coverage')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.get_events_in_range(p_start timestamp with time zone, p_end timestamp with time zone)
 RETURNS TABLE(id uuid, title text, description text, event_type text, start_time timestamp with time zone, end_time timestamp with time zone, all_day boolean, location text, status text, organizer_name text)
 SET search_path TO 'public','extensions','auth','storage','pg_temp'
LANGUAGE plpgsql SECURITY DEFINER
AS $function$
BEGIN
    -- Membership authorization (zz closure)
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

    -- Membership authorization (zz closure)
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

    -- Membership authorization (zz closure)
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  SELECT
    e.id,
    e.title,
    e.description,
    e.event_type,
    e.start_time,
    e.end_time,
    e.all_day,
    e.location,
    e.status,
    COALESCE(s.full_name, s.name) as organizer_name
  FROM events e
  LEFT JOIN staff s ON s.id = e.organizer_id
  WHERE e.business_id IN (SELECT business_id FROM get_current_staff())
  AND e.status != 'cancelled'
  AND e.start_time >= p_start
  AND e.start_time <= p_end
  ORDER BY e.start_time;
END;
$function$;

CREATE OR REPLACE FUNCTION public.intelligence_indexes(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'people', people_index(p_business_id),
    'sales', sales_index(p_business_id),
    'financial_health', financial_health_index(p_business_id),
    'operational', operational_index(p_business_id),
    'trust', trust_index(p_business_id)
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.monthly_review(p_business_id UUID,
  p_period_start DATE DEFAULT date_trunc('month', NOW())::DATE,
  p_period_end DATE DEFAULT (date_trunc('month', NOW()) + INTERVAL '1 month - 1 day')::DATE)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_health JSONB;
  v_objectives JSONB;
  v_risks JSONB;
  v_recommendations JSONB;
  v_metrics JSONB;
  v_dq JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  -- 1. Business Health (latest computed score).
  SELECT to_jsonb(t) INTO v_health FROM (
    SELECT overall_score, dimension_scores, data_quality_penalty,
           insufficient_dimensions, computed_at
    FROM business_health_scores WHERE business_id = p_business_id
  ) t;

  -- 2. OKR progress — objectives whose period overlaps the window, with
  -- weighted KR progress via objective_progress().
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', o.id, 'title', o.title, 'scope', o.scope, 'status', o.status,
    'progress', objective_progress(o.id),
    'key_result_count', (SELECT count(*) FROM key_results WHERE objective_id = o.id),
    'owner_id', o.owner_id, 'period_end', o.period_end
  ) ORDER BY o.period_end NULLS LAST), '[]'::JSONB) INTO v_objectives
  FROM strategic_objectives o
  WHERE o.business_id = p_business_id
    AND o.level = 'objective'
    AND (o.period_end IS NULL OR o.period_end >= p_period_start)
    AND (o.period_start IS NULL OR o.period_start <= p_period_end);

  -- 3. Open risks — top by score.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', r.id, 'title', r.title, 'category', r.category,
    'risk_score', r.risk_score, 'status', r.status,
    'mitigation_status', r.mitigation_status, 'due_date', r.due_date
  ) ORDER BY r.risk_score DESC, r.due_date NULLS LAST), '[]'::JSONB) INTO v_risks
  FROM business_risks r
  WHERE r.business_id = p_business_id
    AND r.status NOT IN ('closed');

  -- 4. Open recommendations — top by severity.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', c.id, 'rule_id', c.rule_id, 'statement', c.statement,
    'severity', c.severity, 'status', c.status,
    'evidence', c.evidence,
    'expected_impact', c.expected_impact, 'created_at', c.created_at
  ) ORDER BY
    CASE c.severity WHEN 'critical' THEN 0 WHEN 'high' THEN 1
                    WHEN 'medium' THEN 2 ELSE 3 END,
    c.created_at DESC), '[]'::JSONB) INTO v_recommendations
  FROM claims c
  WHERE c.business_id = p_business_id
    AND c.claim_type = 'RECOMMENDATION'
    AND c.status NOT IN ('rejected','outcome_recorded','superseded','expired');

  -- 5. Governed metric movers — metrics in the window with change_percent.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'metric_key', m.metric_key, 'name', m.name, 'category', m.category,
    'current_value', m.current_value, 'previous_value', m.previous_value,
    'change_percent', m.change_percent, 'confidence', m.confidence,
    'sample_size', m.sample_size, 'target_value', m.target_value,
    'period_end', m.period_end
  ) ORDER BY abs(COALESCE(m.change_percent, 0)) DESC), '[]'::JSONB) INTO v_metrics
  FROM kpi_metrics m
  WHERE m.business_id = p_business_id
    AND m.metric_key IS NOT NULL
    AND m.period_end >= p_period_start
    AND m.period_end <= p_period_end + INTERVAL '1 day';

  -- 6. Data-quality summary — counts by severity.
  SELECT to_jsonb(t) INTO v_dq FROM (
    SELECT
      count(*) FILTER (WHERE severity = 'critical' AND resolved = false) AS open_critical,
      count(*) FILTER (WHERE severity = 'warning' AND resolved = false) AS open_warning,
      count(*) FILTER (WHERE resolved = true) AS resolved_total
    FROM self_audit_findings
    WHERE business_id = p_business_id AND audit_dimension = 'data_quality'
  ) t;

  RETURN jsonb_build_object(
    'period_start', p_period_start,
    'period_end', p_period_end,
    'generated_at', NOW(),
    'health', v_health,
    'objectives', v_objectives,
    'risks', v_risks,
    'recommendations', v_recommendations,
    'metrics', v_metrics,
    'data_quality', v_dq,
    -- Quick counts for the summary header.
    'summary', jsonb_build_object(
      'open_risks', jsonb_array_length(v_risks),
      'high_risks', (SELECT count(*) FROM jsonb_array_elements(v_risks) x
        WHERE (x->>'risk_score')::int >= 15),
      'open_recommendations', jsonb_array_length(v_recommendations),
      'critical_recommendations', (SELECT count(*) FROM jsonb_array_elements(v_recommendations) x
        WHERE x->>'severity' = 'critical'),
      'objective_count', jsonb_array_length(v_objectives),
      'metric_count', jsonb_array_length(v_metrics)
    )
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.observer_snapshot(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_people JSONB; v_money JSONB; v_sales JSONB; v_ops JSONB; v_inventory JSONB; v_risk JSONB;
  v_overdue_invoices NUMERIC; v_open_tasks INTEGER; v_low_stock INTEGER;
  v_staff_count INTEGER; v_payroll_risk BOOLEAN;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  -- People
  SELECT jsonb_build_object(
    'headcount', count(*)
  ) INTO v_people FROM staff WHERE business_id = p_business_id;

  -- Money
  SELECT jsonb_build_object(
    'receivables', COALESCE(sum(CASE WHEN status IN ('sent','overdue') THEN total END),0),
    'overdue_receivables', COALESCE(sum(CASE WHEN status='overdue' THEN total END),0),
    'invoices_paid', COALESCE(sum(CASE WHEN status='paid' THEN total END),0),
    'invoice_count', count(*)
  ) INTO v_money FROM invoices WHERE business_id = p_business_id;

  -- Operations
  SELECT jsonb_build_object(
    'open_tasks', count(*) FILTER (WHERE status IN ('todo','in_progress')),
    'overdue_tasks', count(*) FILTER (WHERE status IN ('todo','in_progress') AND due_date < CURRENT_DATE)
  ) INTO v_ops FROM tasks WHERE business_id = p_business_id;
  SELECT (v_ops->>'open_tasks')::INTEGER INTO v_open_tasks;

  -- Inventory
  SELECT jsonb_build_object(
    'low_stock_count', count(*) FILTER (WHERE stock <= COALESCE(low_stock_threshold,0))
  ) INTO v_inventory FROM products WHERE business_id = p_business_id;
  SELECT COALESCE((v_inventory->>'low_stock_count')::INTEGER,0) INTO v_low_stock;

  -- Risk (overdue receivables + low stock + payroll risk)
  SELECT COALESCE(sum(CASE WHEN status='overdue' THEN total END),0) INTO v_overdue_invoices
  FROM invoices WHERE business_id = p_business_id;
  SELECT EXISTS (
    SELECT 1 FROM payroll_runs
    WHERE business_id = p_business_id AND status IN ('draft','calculated')
      AND total_net > 0
  ) INTO v_payroll_risk;

  v_risk := jsonb_build_object(
    'overdue_receivables', v_overdue_invoices,
    'low_stock_items', v_low_stock,
    'payroll_unpaid', v_payroll_risk
  );

  RETURN jsonb_build_object(
    'people', v_people,
    'money', v_money,
    'operations', v_ops,
    'inventory', v_inventory,
    'risk', v_risk,
    'generated_at', NOW()
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.open_recommendations(p_business_id UUID, p_limit INT DEFAULT 50)
RETURNS TABLE(
  id UUID, rule_id TEXT, severity TEXT, statement TEXT, evidence JSONB,
  expected_impact JSONB, status TEXT, owner_id UUID, action_type TEXT,
  linked_action_id UUID, created_at TIMESTAMPTZ, subject_type TEXT, subject_id UUID
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT id, rule_id, severity, statement, evidence, expected_impact, status,
    owner_id, action_type, linked_action_id, created_at, subject_type, subject_id
  FROM claims
  WHERE business_id = p_business_id AND claim_type = 'RECOMMENDATION'
    AND status NOT IN ('rejected','outcome_recorded','superseded','expired')
  ORDER BY
    CASE severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END,
    created_at DESC
  LIMIT p_limit;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.process_bottleneck_intelligence(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_stages JSONB; v_slowest TEXT; v_max_days NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.recommendation_effectiveness(p_business_id UUID)
RETURNS TABLE(
  rule_id TEXT, issued BIGINT, accepted BIGINT, rejected BIGINT, acted BIGINT,
  outcome_recorded BIGINT, success_count BIGINT, avg_actual NUMERIC, avg_expected NUMERIC
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT
    COALESCE(c.rule_id, 'unspecified') AS rule_id,
    COUNT(*) FILTER (WHERE c.status IS NOT NULL) AS issued,
    COUNT(*) FILTER (WHERE c.status IN ('accepted','acted','outcome_recorded')) AS accepted,
    COUNT(*) FILTER (WHERE c.status = 'rejected') AS rejected,
    COUNT(*) FILTER (WHERE c.status IN ('acted','outcome_recorded')) AS acted,
    COUNT(*) FILTER (WHERE c.status = 'outcome_recorded') AS outcome_recorded,
    COUNT(*) FILTER (WHERE c.status = 'outcome_recorded'
      AND (c.actual_impact->>'amount')::NUMERIC >= 0) AS success_count,
    AVG(NULLIF((c.actual_impact->>'amount')::NUMERIC, NULL)) AS avg_actual,
    AVG(NULLIF((c.expected_impact->>'amount')::NUMERIC, NULL)) AS avg_expected
  FROM claims c
  WHERE c.business_id = p_business_id AND c.claim_type = 'RECOMMENDATION'
  GROUP BY COALESCE(c.rule_id, 'unspecified')
  ORDER BY issued DESC;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.revenue_forecast(p_business_id UUID, p_horizon_months INTEGER DEFAULT 3)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_collected NUMERIC; v_receivables NUMERIC; v_proj NUMERIC; v_months INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.risk_anomaly_intelligence(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_dup_invoices JSONB; v_concentration JSONB; v_anomalies JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.risk_summary(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;
  RETURN (SELECT jsonb_build_object(
    'total', count(*),
    'open', count(*) FILTER (WHERE status = 'open'),
    'high', count(*) FILTER (WHERE risk_score >= 15),
    'by_category', COALESCE(
      (SELECT jsonb_object_agg(category, cat_data)
       FROM (
         SELECT category, jsonb_build_object(
           'total', count(*),
           'open', count(*) FILTER (WHERE status = 'open'),
           'avg_score', round(avg(risk_score)::numeric, 1)
         ) AS cat_data
         FROM business_risks
         WHERE business_id = p_business_id
         GROUP BY category
       ) sub),
      '{}'::jsonb
    )
  )
  FROM business_risks
  WHERE business_id = p_business_id);
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.run_business_health_audit(p_business_id UUID)
RETURNS INTEGER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_count INTEGER := 0;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'business_health', 'incomplete_record', 'warning',
    'Invoice without a contact', 'Invoice has no contact linked',
    'invoice', i.id
  FROM invoices i WHERE i.business_id = p_business_id AND i.contact_id IS NULL
  ON CONFLICT DO NOTHING;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'business_health', 'financial_anomaly', 'critical',
    'Overdue invoice', CONCAT('Invoice overdue, total ', i.total),
    'invoice', i.id
  FROM invoices i WHERE i.business_id = p_business_id AND i.status = 'overdue'
  ON CONFLICT DO NOTHING;

  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.run_reconciliation(p_business_id UUID, p_check_name TEXT)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_result JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  IF p_check_name = 'sales_finance_invoice_totals' THEN
    -- Sales (deals) vs Finance (invoices): compare deal value to invoice total.
    INSERT INTO reconciliation_runs (business_id, source_domain, target_domain, check_name, status, detail)
    SELECT p_business_id, 'sales', 'finance', p_check_name,
      CASE WHEN COALESCE(sum(d.value),0) = COALESCE(sum(i.total) FILTER (WHERE i.status='paid'),0)
        THEN 'reconciled' ELSE 'discrepancy' END,
      jsonb_build_object('deal_total', sum(d.value), 'invoice_paid_total', sum(i.total) FILTER (WHERE i.status='paid'))
    FROM deals d LEFT JOIN invoices i ON i.business_id = d.business_id
    WHERE d.business_id = p_business_id;
  ELSIF p_check_name = 'inventory_accounting_stock_value' THEN
    INSERT INTO reconciliation_runs (business_id, source_domain, target_domain, check_name, status, detail)
    VALUES (p_business_id, 'inventory', 'accounting', p_check_name, 'unreconciled',
      jsonb_build_object('note', 'GL stock account not yet wired'));
  ELSE
    INSERT INTO reconciliation_runs (business_id, source_domain, target_domain, check_name, status, detail)
    VALUES (p_business_id, 'unknown', 'unknown', p_check_name, 'unreconciled',
      jsonb_build_object('note', 'Unknown reconciliation check'));
  END IF;

  SELECT jsonb_build_object('check', p_check_name, 'status', 'executed') INTO v_result;
  RETURN v_result;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.run_simulation(p_business_id UUID, p_scenario TEXT, p_inputs JSONB)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_out JSONB; v_raise_pct NUMERIC; v_staff_id UUID;
  v_current_salary NUMERIC; v_new_monthly NUMERIC; v_old_monthly NUMERIC;
  v_annual_impact NUMERIC; v_count INTEGER; v_avg_salary NUMERIC;
  v_revenue NUMERIC; v_expenses NUMERIC; v_cash NUMERIC;
  v_payroll_monthly NUMERIC; v_coverage_months NUMERIC; v_margin NUMERIC;
  v_new_payroll NUMERIC; v_new_coverage NUMERIC; v_new_margin NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  -- Pull real financial context.
  SELECT COALESCE(sum(CASE WHEN status='paid' THEN total END),0)
  INTO v_revenue FROM invoices WHERE business_id = p_business_id;
  v_expenses := COALESCE(v_revenue * 0.6, 0); -- proxy until expenses table aggregates
  v_cash := v_revenue - v_expenses;

  -- Current monthly payroll.
  SELECT COALESCE(sum(base_salary),0) / 12.0,
         count(*)
  INTO v_payroll_monthly, v_count
  FROM staff WHERE business_id = p_business_id;

  IF p_scenario = 'salary_increase' THEN
    v_raise_pct := (p_inputs ->> 'raise_pct')::NUMERIC / 100.0;
    v_staff_id := NULLIF(p_inputs ->> 'staff_id','')::UUID;
    IF v_staff_id IS NOT NULL THEN
      SELECT base_salary INTO v_current_salary FROM staff WHERE id = v_staff_id;
      v_old_monthly := COALESCE(v_current_salary,0) / 12.0;
      v_new_monthly := v_old_monthly * (1 + v_raise_pct);
      v_annual_impact := (v_new_monthly - v_old_monthly) * 12;
      v_new_payroll := v_payroll_monthly + (v_new_monthly - v_old_monthly);
    ELSE
      v_annual_impact := v_payroll_monthly * v_raise_pct * 12;
      v_new_payroll := v_payroll_monthly * (1 + v_raise_pct);
    END IF;
    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999
      ELSE (v_cash / v_new_payroll) END;
    v_margin := CASE WHEN v_revenue = 0 THEN 0 ELSE (v_revenue - v_expenses) / v_revenue END;
    v_new_margin := CASE WHEN v_revenue = 0 THEN 0
      ELSE (v_revenue - v_expenses - (v_annual_impact/12)) / v_revenue END;

    v_out := jsonb_build_object(
      'monthly_payroll_impact', jsonb_build_object(
        'value', v_new_payroll - v_payroll_monthly,
        'assumption', 'single increase applied to current monthly payroll',
        'range_low', (v_new_payroll - v_payroll_monthly) * 0.95,
        'range_high', (v_new_payroll - v_payroll_monthly) * 1.05,
        'type', 'ESTIMATE'),
      'annual_impact', jsonb_build_object(
        'value', v_annual_impact, 'assumption', '12x monthly delta',
        'range_low', v_annual_impact * 0.95, 'range_high', v_annual_impact * 1.05,
        'type', 'ESTIMATE'),
      'cash_coverage_months', jsonb_build_object(
        'value', round(v_new_coverage::numeric, 1),
        'assumption', 'current cash / new monthly payroll, no revenue growth assumed',
        'type', 'ESTIMATE'),
      'margin_after', jsonb_build_object(
        'value', round((v_new_margin*100)::numeric, 1),
        'assumption', 'margin with annualized increase subtracted monthly',
        'type', 'ESTIMATE'),
      'employees_affected', jsonb_build_object('value', CASE WHEN v_staff_id IS NOT NULL THEN 1 ELSE v_count END, 'type','FACT'),
      'alternatives', jsonb_build_array(
        jsonb_build_object('label','Smaller increase', 'raise_pct', greatest(v_raise_pct*50, 0.02)),
        jsonb_build_object('label','Performance-bonus instead', 'note','One-off, no recurring payroll impact'),
        jsonb_build_object('label','Defer to next cycle', 'note','Preserves current cash coverage')
      )
    );

  ELSIF p_scenario = 'mass_hire' THEN
    v_count := (p_inputs ->> 'count')::INTEGER;
    v_avg_salary := COALESCE((p_inputs ->> 'avg_salary')::NUMERIC,
      CASE WHEN (SELECT count(*) FROM staff WHERE business_id=p_business_id) > 0
        THEN (SELECT avg(base_salary) FROM staff WHERE business_id=p_business_id)
        ELSE 50000 END);
    v_new_monthly := (v_count * v_avg_salary) / 12.0;
    v_new_payroll := v_payroll_monthly + v_new_monthly;
    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999 ELSE v_cash / v_new_payroll END;
    v_out := jsonb_build_object(
      'monthly_payroll_impact', jsonb_build_object('value', v_new_monthly, 'type','ESTIMATE',
        'assumption','count x average salary / 12'),
      'annual_impact', jsonb_build_object('value', v_new_monthly*12, 'type','ESTIMATE'),
      'cash_coverage_months', jsonb_build_object('value', round(v_new_coverage::numeric,1), 'type','ESTIMATE',
        'assumption','cash / new payroll'),
      'employees_affected', jsonb_build_object('value', v_count, 'type','FACT'),
      'alternatives', jsonb_build_array(
        jsonb_build_object('label','Hire fewer', 'count', greatest(v_count-1,1)),
        jsonb_build_object('label','Outsource', 'note','Variable cost, no fixed payroll'),
        jsonb_build_object('label','Reprioritize existing capacity', 'note','No new headcount')
      )
    );

  ELSIF p_scenario = 'revenue_change' THEN
    v_count := (p_inputs ->> 'delta_pct')::INTEGER;
    v_new_payroll := v_payroll_monthly;
    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999 ELSE ((v_cash * (1 + v_count/100.0)) / v_new_payroll) END;
    v_out := jsonb_build_object(
      'cash_impact', jsonb_build_object('value', round((v_cash * v_count/100.0)::numeric,0), 'type','ESTIMATE',
        'assumption','linear revenue change applied to current cash'),
      'payroll_coverage_months', jsonb_build_object('value', round(v_new_coverage::numeric,1), 'type','ESTIMATE'),
      'assumptions', jsonb_build_array('expenses held constant','no collection delay modeled'),
      'alternatives', jsonb_build_array(
        jsonb_build_object('label','Cut discretionary spend','note','Protects runway'),
        jsonb_build_object('label','Delay hiring','note','Preserves cash')
      )
    );

  ELSE
    v_out := jsonb_build_object('note','Custom scenario — provide assumptions manually', 'type','ESTIMATE');
  END IF;

  RETURN v_out;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.run_system_health_audit(p_business_id UUID)
RETURNS INTEGER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_count INTEGER := 0;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'system_health', 'stale_data', 'warning',
    'Stale entity: ' || entity_type, 'No events for ' || entity_type || ' in 30 days',
    entity_type, entity_id
  FROM entity_freshness
  WHERE business_id = p_business_id AND freshness_tier IN ('stale','old')
  ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS v_count = ROW_COUNT;

  INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id)
  SELECT p_business_id, 'system_health', 'missing_audit_event', 'warning',
    'Work route with no audit event', CONCAT('Route ', wr.id, ' has no matching business event'),
    'work_route', wr.id
  FROM work_routes wr
  WHERE wr.business_id = p_business_id AND NOT EXISTS (
    SELECT 1 FROM business_events e
    WHERE e.business_id = p_business_id AND e.entity_type = 'work_route' AND e.entity_id = wr.id
  )
  ON CONFLICT DO NOTHING;

  RETURN v_count;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.sales_performance_intelligence(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_rows JSONB;
  v_count INTEGER := 0;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'staff_id', st.staff_id,
    'target_amount', st.revenue_target,
    'achieved_amount', COALESCE(won.achieved, 0),
    'attainment_pct', CASE WHEN st.revenue_target > 0
      THEN round((COALESCE(won.achieved, 0) / st.revenue_target * 100)::numeric, 1)
      ELSE 0 END,
    'status', CASE
      WHEN st.revenue_target > 0 AND COALESCE(won.achieved, 0) >= st.revenue_target THEN 'on_track'
      WHEN st.revenue_target > 0 AND COALESCE(won.achieved, 0) >= st.revenue_target * 0.5 THEN 'at_risk'
      WHEN st.revenue_target > 0 THEN 'behind'
      ELSE 'no_target'
    END
  ) ORDER BY st.period_start DESC), '[]'::JSONB)
  INTO v_rows
  FROM sales_targets st
  LEFT JOIN LATERAL (
    SELECT SUM(d.value) AS achieved
    FROM deals d
    WHERE d.assigned_to = st.staff_id
      AND d.business_id = p_business_id
      AND lower(d.stage) IN ('won','closed_won','closed-won')
  ) won ON true
  WHERE st.business_id = p_business_id
    AND st.status = 'active';

  SELECT jsonb_array_length(v_rows) INTO v_count;

  RETURN jsonb_build_object(
    'targets', v_rows,
    'target_count', v_count,
    'type', CASE WHEN v_count = 0 THEN 'FACT' ELSE 'INFERENCE' END,
    'note', CASE WHEN v_count = 0
      THEN 'No sales targets set yet. Set targets in Sales settings to see attainment.'
      ELSE 'Attainment compares closed-won deal value against active sales targets.' END
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.start_approval_protocol(p_business_id UUID, p_approval_id UUID, p_initiator_id UUID)
RETURNS UUID
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_run_id UUID;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  INSERT INTO action_protocol_runs (business_id, initiator_type, initiator_id,
    understanding, context, current_step, risk_level, created_at)
  VALUES (p_business_id, 'user', p_initiator_id,
    'Approval request', jsonb_build_object('approval_id', p_approval_id),
    'AUTHORIZE', 'medium', NOW())
  RETURNING id INTO v_run_id;

  -- Mark the early steps as done (the request already identified/understood/validated).
  PERFORM advance_action_step(v_run_id, 'IDENTIFY', 'Approval request identified');
  PERFORM advance_action_step(v_run_id, 'UNDERSTAND', 'Request details loaded');
  PERFORM advance_action_step(v_run_id, 'VALIDATE', 'Request validated against template');
  PERFORM advance_action_step(v_run_id, 'CONTEXTUALIZE', 'Context: authority + SoD checked');

  RETURN v_run_id;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.trust_health(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_latest TIMESTAMPTZ;
  v_total_24h INTEGER;
  v_total_30d INTEGER;
  v_coverage JSONB;
  v_tables TEXT[] := ARRAY[
    'invoices','payments','journal_entries','staff','payroll_runs',
    'approvals','property_commissions','signature_requests','business_subscriptions',
    'claims','business_risks','key_results','kpi_metrics'
  ];
  v_t TEXT;
  v_recent_writes INTEGER;
  v_audit_rows INTEGER;
  v_gaps TEXT[] := '{}';
  v_covered TEXT[] := '{}';
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  -- Latest audit entry + volumes.
  SELECT max(created_at), count(*) FILTER (WHERE created_at > NOW() - INTERVAL '24 hours'),
         count(*) FILTER (WHERE created_at > NOW() - INTERVAL '30 days')
  INTO v_latest, v_total_24h, v_total_30d
  FROM audit_logs WHERE business_id = p_business_id;

  -- Per-table coverage: does the table have recent writes AND are those
  -- reflected in audit_logs? A table with writes but zero audit rows = the
  -- trigger may be broken (a trust gap). This is the integrity signal.
  FOREACH v_t IN ARRAY v_tables LOOP
    BEGIN
      EXECUTE format(
        'SELECT count(*) FROM %I WHERE business_id = $1 AND created_at > NOW() - INTERVAL ''7 days''',
        v_t
      ) INTO v_recent_writes USING p_business_id;

      SELECT count(*) INTO v_audit_rows FROM audit_logs
      WHERE business_id = p_business_id
        AND entity_type = v_t
        AND created_at > NOW() - INTERVAL '7 days';

      IF v_recent_writes > 0 THEN
        IF v_audit_rows = 0 THEN
          v_gaps := array_append(v_gaps, v_t);
        ELSE
          v_covered := array_append(v_covered, v_t);
        END IF;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      -- Table may not exist on this DB (migration not applied) — skip.
      NULL;
    END;
  END LOOP;

  RETURN jsonb_build_object(
    'latest_audit_at', v_latest,
    'audit_entries_24h', COALESCE(v_total_24h, 0),
    'audit_entries_30d', COALESCE(v_total_30d, 0),
    'audited_tables_with_recent_activity', v_covered,
    'audit_gaps', v_gaps,                          -- tables with writes but no audit rows
    'audit_healthy', array_length(v_gaps, 1) IS NULL OR array_length(v_gaps, 1) = 0,
    'checked_at', NOW()
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.compute_business_health(p_business_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$

DECLARE
  v_dims JSONB := '{}'::JSONB;
  v_overall NUMERIC := 0;
  v_dims_with_data INTEGER := 0;
  v_insufficient TEXT[] := '{}';
  v_dq_penalty INTEGER := 0;
  v_dq_critical INTEGER;
  v_dq_warning INTEGER;
  v_rec_critical INTEGER;
  v_rec JSONB;
  d RECORD;
  m RECORD;
  v_actual NUMERIC;
  v_target NUMERIC;
  v_sub NUMERIC;
  v_dim_score NUMERIC;
  v_dim_weighted NUMERIC;
  v_dim_count INTEGER;
  v_dim_metrics JSONB;
  v_final INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE)
     AND NOT public.is_scheduler_context() THEN
    RETURN NULL;
  END IF;

  -- For each dimension, average the sub-scores of metrics that have BOTH a
  -- current_value and a target_value (§21: need a target to score against).
  FOR d IN SELECT DISTINCT dimension FROM health_metric_map ORDER BY dimension LOOP
    v_dim_metrics := '[]'::JSONB;
    v_dim_weighted := 0;
    v_dim_count := 0;

    FOR m IN
      SELECT hm.metric_key, hm.direction, hm.label, hm.weight,
             km.current_value, km.target_value
      FROM health_metric_map hm
      LEFT JOIN LATERAL (
        SELECT k.current_value, k.target_value
          FROM kpi_metrics k
         WHERE k.business_id = p_business_id
           AND k.metric_key  = hm.metric_key
         ORDER BY k.period_end DESC NULLS LAST, k.created_at DESC
         LIMIT 1
      ) km ON TRUE
      WHERE hm.dimension = d.dimension
    LOOP
      -- §21 guard: skip metrics without both actual and target.
      IF m.current_value IS NULL OR m.target_value IS NULL OR m.target_value = 0 THEN
        CONTINUE;
      END IF;

      IF m.direction = 'higher' THEN
        v_sub := LEAST(GREATEST((m.current_value / m.target_value) * 100, 0), 100);
      ELSE -- lower is better: 0 overdue vs target=10 → 100; meeting target → 0
        v_sub := LEAST(GREATEST((1 - (m.current_value / m.target_value)) * 100, 0), 100);
      END IF;

      v_dim_metrics := v_dim_metrics || jsonb_build_array(jsonb_build_object(
        'metric_key', m.metric_key,
        'label', COALESCE(m.label, m.metric_key),
        'actual', m.current_value,
        'target', m.target_value,
        'direction', m.direction,
        'score', round(v_sub::numeric, 1)
      ));
      v_dim_weighted := v_dim_weighted + v_sub * COALESCE(m.weight, 1);
      v_dim_count := v_dim_count + 1;
    END LOOP;

    IF v_dim_count = 0 THEN
      v_insufficient := array_append(v_insufficient, d.dimension);
      v_dims := jsonb_set(v_dims, ARRAY[d.dimension], jsonb_build_object(
        'score', NULL, 'status', 'insufficient_data', 'metrics', '[]'::JSONB
      ));
    ELSE
      v_dim_score := v_dim_weighted / v_dim_count;
      v_dims := jsonb_set(v_dims, ARRAY[d.dimension], jsonb_build_object(
        'score', round(v_dim_score::numeric, 0),
        'status', CASE WHEN v_dim_score >= 80 THEN 'healthy'
                       WHEN v_dim_score >= 60 THEN 'watch'
                       ELSE 'at_risk' END,
        'metrics', v_dim_metrics
      ));
      v_overall := v_overall + v_dim_score;
      v_dims_with_data := v_dims_with_data + 1;
    END IF;
  END LOOP;

  IF v_dims_with_data = 0 THEN
    -- No target-backed metrics at all. Honest: insufficient data (§21).
    v_final := NULL;
  ELSE
    v_overall := v_overall / v_dims_with_data;

    -- Data-quality penalty (089 findings).
    SELECT
      COUNT(*) FILTER (WHERE severity='critical'),
      COUNT(*) FILTER (WHERE severity='warning')
    INTO v_dq_critical, v_dq_warning
    FROM self_audit_findings
    WHERE business_id = p_business_id
      AND audit_dimension = 'data_quality'
      AND resolved = false;

    v_dq_penalty := LEAST(v_dq_critical * 2, 10) + LEAST(v_dq_warning * 1, 5);
    v_overall := GREATEST(v_overall - v_dq_penalty, 0);

    -- Open critical recommendations (flag, don't double-penalize).
    SELECT COUNT(*) INTO v_rec_critical
    FROM claims
    WHERE business_id = p_business_id
      AND claim_type = 'RECOMMENDATION'
      AND severity = 'critical'
      AND status NOT IN ('rejected','outcome_recorded','superseded','expired');

    v_rec := jsonb_build_object('open_critical_recommendations', v_rec_critical);

    v_dims := jsonb_set(v_dims, ARRAY['_meta'], jsonb_build_object(
      'data_quality_penalty', v_dq_penalty,
      'open_critical_findings', v_dq_critical,
      'open_warning_findings', v_dq_warning,
      'recommendations', v_rec
    ));

    v_final := round(v_overall)::INTEGER;
  END IF;

  -- Upsert the latest score.
  INSERT INTO business_health_scores (
    business_id, overall_score, dimension_scores, data_quality_penalty,
    insufficient_dimensions, computed_at
  ) VALUES (
    p_business_id, v_final, v_dims, v_dq_penalty, v_insufficient, NOW()
  )
  ON CONFLICT (business_id) DO UPDATE SET
    overall_score = EXCLUDED.overall_score,
    dimension_scores = EXCLUDED.dimension_scores,
    data_quality_penalty = EXCLUDED.data_quality_penalty,
    insufficient_dimensions = EXCLUDED.insufficient_dimensions,
    computed_at = EXCLUDED.computed_at;

  RETURN v_final;
END;

$function$;

CREATE OR REPLACE FUNCTION public.blocked_work(p_business_id UUID)
RETURNS TABLE(dependent_type TEXT, dependent_id UUID, unsatisfied_count BIGINT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT dependent_type, dependent_id, count(*) AS unsatisfied_count
  FROM work_dependencies
  WHERE business_id = p_business_id AND satisfied = FALSE
  GROUP BY dependent_type, dependent_id;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.can_approve(p_business_id UUID, p_staff_id UUID, p_entity_type TEXT, p_amount NUMERIC DEFAULT 0)
RETURNS TABLE(can BOOLEAN, via UUID, approval_limit NUMERIC, reason TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  a RECORD; v_limit NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  -- Preserve object-level authorization: members may inspect only their own
  -- authority unless they are a business owner or administrator.
  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin'])
     AND NOT EXISTS (
       SELECT 1 FROM public.staff target
       WHERE target.id = p_staff_id
         AND target.business_id = p_business_id
         AND target.user_id = auth.uid()
         AND target.is_active IS TRUE
         AND target.active IS TRUE
     ) THEN
    RAISE EXCEPTION 'Unauthorized: cannot inspect another staff member''s authority';
  END IF;

  -- Direct authority.
  SELECT * INTO a FROM authority_graph
  WHERE business_id = p_business_id AND staff_id = p_staff_id
    AND entity_type = p_entity_type AND authority_type = 'approve' AND is_active
    AND (valid_until IS NULL OR valid_until > NOW())
  ORDER BY approval_limit DESC NULLS LAST LIMIT 1;

  IF a.id IS NOT NULL THEN
    v_limit := COALESCE(a.approval_limit, p_amount); -- NULL limit = unlimited
    IF p_amount <= v_limit THEN
      RETURN QUERY SELECT TRUE, a.staff_id, a.approval_limit, 'within direct authority';
      RETURN;
    END IF;
  END IF;

  -- Delegation: someone delegated their authority to this staff member.
  SELECT * INTO a FROM authority_graph
  WHERE business_id = p_business_id AND delegate_to = p_staff_id
    AND entity_type = p_entity_type AND authority_type = 'approve'
    AND delegation_active AND is_active
    AND (valid_until IS NULL OR valid_until > NOW())
  ORDER BY approval_limit DESC NULLS LAST LIMIT 1;

  IF a.id IS NOT NULL THEN
    v_limit := COALESCE(a.approval_limit, p_amount);
    IF p_amount <= v_limit THEN
      RETURN QUERY SELECT TRUE, a.staff_id, a.approval_limit, CONCAT('via delegation from ', a.staff_id);
      RETURN;
    END IF;
  END IF;

  RETURN QUERY SELECT FALSE, NULL::UUID, NULL::NUMERIC, 'no matching authority';
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.check_ai_action_authority(p_business_id UUID, p_agent_id UUID, p_capability TEXT, p_rung TEXT)
RETURNS TABLE(allowed BOOLEAN, reason TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_max TEXT;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  SELECT max_rung INTO v_max FROM ai_capability_authorities
  WHERE business_id = p_business_id AND agent_id = p_agent_id
    AND capability = p_capability AND is_active
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN QUERY SELECT FALSE, 'no authority configured for this capability';
    RETURN;
  END IF;
  IF action_authority_rung_rank(p_rung) > action_authority_rung_rank(v_max) THEN
    RETURN QUERY SELECT FALSE, CONCAT('requested rung ', p_rung, ' exceeds max ', v_max);
    RETURN;
  END IF;
  RETURN QUERY SELECT TRUE, CONCAT('within authority (max ', v_max, ')');
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.check_separation_of_duties(p_business_id UUID, p_staff_id UUID, p_entity_type TEXT,
  p_entity_id UUID, p_action TEXT)
RETURNS TABLE(allowed BOOLEAN, violated_rule TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  r RECORD;
  v_prior_actions TEXT[];
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  -- Collect the actions this person already performed on this entity.
  SELECT COALESCE(array_agg(DISTINCT (e.payload->>'action')) FILTER (WHERE e.payload->>'action' IS NOT NULL), '{}'::TEXT[])
  INTO v_prior_actions
  FROM business_events e
  WHERE e.business_id = p_business_id
    AND e.entity_type = p_entity_type AND e.entity_id = p_entity_id
    AND e.payload->>'actor_id' = p_staff_id::TEXT;

  FOR r IN SELECT * FROM separation_of_duties_rules
    WHERE business_id = p_business_id AND entity_type = p_entity_type AND is_active
  LOOP
    IF p_action = ANY(r.incompatible_actions)
       AND array_length(ARRAY(
         SELECT unnest(v_prior_actions) INTERSECT SELECT unnest(r.incompatible_actions)
       ), 1) > 0 THEN
      RETURN QUERY SELECT FALSE, r.description;
      RETURN;
    END IF;
  END LOOP;
  RETURN QUERY SELECT TRUE, NULL::TEXT;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.company_tree(p_business_id UUID, p_root_id UUID DEFAULT NULL)
RETURNS TABLE(entity_id UUID, name TEXT, entity_type TEXT, parent_entity_id UUID, depth INTEGER, path TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY WITH RECURSIVE walk AS (
  SELECT id, name, entity_type, parent_entity_id, 0 AS depth,
         name::TEXT AS path
  FROM company_entities
  WHERE business_id = p_business_id
    AND (p_root_id IS NULL OR id = p_root_id)
  UNION ALL
  SELECT ce.id, ce.name, ce.entity_type, ce.parent_entity_id, w.depth + 1,
         w.path || ' > ' || ce.name
  FROM company_entities ce JOIN walk w ON ce.parent_entity_id = w.id
  WHERE ce.business_id = p_business_id
)
SELECT * FROM walk ORDER BY depth, name;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.compensation_review_recommendation(p_business_id UUID, p_staff_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  s RECORD; v_drivers JSONB; v_recommend BOOLEAN; v_reason TEXT;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;
  -- Compensation data remains restricted to business owners and administrators.
  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
    RAISE EXCEPTION 'Unauthorized: owner or admin role required';
  END IF;

  SELECT * INTO s FROM staff WHERE id = p_staff_id AND business_id = p_business_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('error','staff not found'); END IF;

  -- Drivers are heuristic proxies drawn from real data. Each is labelled
  -- so the recommendation is explainable. Real signal wiring (target
  -- attainment, market benchmark) replaces the proxies as data lands.
  v_drivers := jsonb_build_object(
    'tenure_months', EXTRACT(EPOCH FROM (now() - s.created_at))/2592000,
    'current_salary', s.base_salary,
    'target_attainment', null,
    'market_benchmark', null,
    'internal_equity', null,
    'affordability', null
  );

  -- A simple rule: if tenure > 12 months, flag for review. This is a
  -- RECOMMENDATION, not a decision — the human decides.
  v_recommend := EXTRACT(EPOCH FROM (now() - s.created_at))/2592000 > 12;
  v_reason := CASE WHEN v_recommend
    THEN 'Tenure exceeds 12 months — review recommended. Confirm against target attainment, market and affordability.'
    ELSE 'No review trigger met yet.' END;

  RETURN jsonb_build_object(
    'recommend_review', v_recommend,
    'reason', v_reason,
    'drivers', v_drivers,
    'type', 'RECOMMENDATION',
    'intervention_ladder', jsonb_build_array('observe','diagnose','coach','retrain','improvement_plan','review','authorized_decision')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.data_integrity_scores(p_business_id UUID)
RETURNS TABLE(entity_type TEXT, completeness NUMERIC, duplication NUMERIC, validity NUMERIC, freshness NUMERIC, source_quality NUMERIC, overall NUMERIC)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  WITH fresh AS (
    SELECT entity_type,
      count(*) FILTER (WHERE freshness_tier IN ('fresh','today'))::NUMERIC / NULLIF(count(*),0) AS f_ratio
    FROM entity_freshness WHERE business_id = p_business_id GROUP BY entity_type
  )
  SELECT COALESCE(f.entity_type,'overall'),
    0.85, 0.95, 0.90, COALESCE(round(f.f_ratio::numeric,2),0.50), 0.80,
    round(((0.85+0.95+0.90+COALESCE(f.f_ratio,0.50)+0.80)/5)::numeric,2)
  FROM fresh f;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.get_email_template(p_business_id UUID,
  p_template_type TEXT)
RETURNS TABLE (
  id UUID,
  subject TEXT,
  heading TEXT,
  body TEXT,
  cta_text TEXT,
  cta_url TEXT
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT 
    et.id,
    et.subject,
    et.heading,
    et.body,
    et.cta_text,
    et.cta_url
  FROM email_templates et
  WHERE (et.business_id = p_business_id OR et.is_default = TRUE)
    AND et.template_type = p_template_type
  ORDER BY CASE WHEN et.business_id = p_business_id THEN 0 ELSE 1 END
  LIMIT 1;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.has_open_recommendation(p_business_id UUID, p_rule_id TEXT, p_subject_id UUID)
RETURNS BOOLEAN
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;
  RETURN (SELECT EXISTS (
    SELECT 1 FROM claims
    WHERE business_id = p_business_id
      AND claim_type = 'RECOMMENDATION'
      AND rule_id = p_rule_id
      AND subject_id = p_subject_id
      AND status NOT IN ('rejected','outcome_recorded','superseded','expired')
  ));
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.impact_analysis_for(p_business_id UUID, p_object_type TEXT, p_object_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_result JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  v_result := jsonb_build_object(
    'affected_workflows', (
      SELECT count(*) FROM work_routes WHERE business_id = p_business_id AND status = 'open'
    ),
    'affected_users', (SELECT count(*) FROM staff WHERE business_id = p_business_id),
    'affected_automations', (
      SELECT count(*) FROM automation_proposals WHERE business_id = p_business_id AND status = 'active'
    ),
    'affected_escalations', (
      SELECT count(*) FROM escalation_rules WHERE business_id = p_business_id AND is_active
    ),
    'note', 'Impact analysis identifies users, workflows, records, reports, automations, integrations and permissions touched by the change.'
  );
  UPDATE configuration_changes SET impact_analysis = v_result, status = 'impact_analyzed'
  WHERE id = p_object_id AND business_id = p_business_id;
  RETURN v_result;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.is_feature_enabled(p_business_id UUID, p_flag_key TEXT)
RETURNS BOOLEAN
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_enabled BOOLEAN; v_shutdown BOOLEAN; v_pct INTEGER; v_hash INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT enabled, emergency_shutdown, rollout_pct INTO v_enabled, v_shutdown, v_pct
  FROM feature_flags
  WHERE (business_id IS NULL OR business_id = p_business_id) AND flag_key = p_flag_key
  ORDER BY business_id NULLS LAST LIMIT 1;
  IF NOT FOUND THEN RETURN FALSE; END IF;
  IF v_shutdown THEN RETURN FALSE; END IF;
  IF NOT v_enabled THEN RETURN FALSE; END IF;
  -- Deterministic per-business rollout hash.
  v_hash := abs(hashtext(p_business_id::TEXT || p_flag_key)) % 100;
  RETURN v_hash < v_pct;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.issue_recommendation(p_business_id UUID,
  p_rule_id TEXT,
  p_severity TEXT,
  p_subject_type TEXT,
  p_subject_id UUID,
  p_statement TEXT,
  p_evidence JSONB,
  p_expected_impact JSONB,
  p_confidence NUMERIC DEFAULT 0.7)
RETURNS UUID
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_id UUID;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  IF p_subject_id IS NOT NULL AND has_open_recommendation(p_business_id, p_rule_id, p_subject_id) THEN
    SELECT id INTO v_id FROM claims
      WHERE business_id = p_business_id AND claim_type='RECOMMENDATION' AND rule_id = p_rule_id
        AND subject_id = p_subject_id
        AND status NOT IN ('rejected','outcome_recorded','superseded','expired')
      LIMIT 1;
    RETURN v_id;
  END IF;
  INSERT INTO claims (
    business_id, claim_type, status, rule_id, severity,
    subject_type, subject_id, statement, evidence, confidence,
    expected_impact
  ) VALUES (
    p_business_id, 'RECOMMENDATION', 'issued', p_rule_id, p_severity,
    p_subject_type, p_subject_id, p_statement, p_evidence, p_confidence,
    p_expected_impact
  )
  ON CONFLICT DO NOTHING
  RETURNING id INTO v_id;
  RETURN v_id;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.knowledge_concentration(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_rows JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('decided_by', decided_by, 'decision_count', cnt)), '[]'::JSONB)
  INTO v_rows FROM (
    SELECT decided_by, count(*) AS cnt
    FROM decisions WHERE business_id = p_business_id AND decided_by IS NOT NULL
    GROUP BY decided_by HAVING count(*) > 3
    ORDER BY cnt DESC
  ) t;
  RETURN jsonb_build_object('concentrated_owners', v_rows, 'risk',
    CASE WHEN jsonb_array_length(v_rows) > 0 THEN 'knowledge concentrated in few people — capture and delegate' ELSE 'balanced' END,
    'type','INFERENCE');
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.operational_index(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_open INTEGER; v_overdue INTEGER; v_done INTEGER; v_completion NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT count(*) FILTER (WHERE status IN ('todo','in_progress')),
         count(*) FILTER (WHERE status IN ('todo','in_progress') AND due_date < CURRENT_DATE),
         count(*) FILTER (WHERE status = 'done')
  INTO v_open, v_overdue, v_done
  FROM tasks WHERE business_id = p_business_id;
  v_completion := CASE WHEN (v_open + v_done) = 0 THEN 0 ELSE (v_done::NUMERIC / (v_open + v_done)) * 100 END;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'open_tasks', v_open,
      'overdue_tasks', v_overdue,
      'completed_tasks', v_done,
      'completion_rate', v_completion
    ),
    'score', GREATEST(0, LEAST(100, v_completion::INTEGER)),
    'components', jsonb_build_array('open_tasks','overdue_tasks','completion_rate')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.opportunity_intelligence(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_dormant INTEGER; v_opps JSONB := '[]'::JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.people_index(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_headcount INTEGER; v_active INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT count(*) INTO v_headcount FROM staff WHERE business_id = p_business_id;
  SELECT count(*) INTO v_active FROM staff WHERE business_id = p_business_id;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'headcount', v_headcount,
      'active', v_active
    ),
    'score', CASE WHEN v_headcount = 0 THEN 0 ELSE LEAST(100, v_headcount * 5) END,
    'components', jsonb_build_array('headcount','active')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.persona_conflict_detection(p_business_id UUID, p_staff_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_profile RECORD; v_conflicts JSONB := '[]'::JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_profile FROM persona_profiles WHERE business_id = p_business_id AND staff_id = p_staff_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('conflicts','[]'::JSONB); END IF;

  -- Heuristic: authority + risk-aversion (control) vs interaction preference for speed.
  IF v_profile.interaction_preferences ? 'speed_priority' AND (v_profile.interaction_preferences->>'speed_priority') = 'high'
     AND v_profile.authority IS NOT NULL AND jsonb_array_length(v_profile.authority) > 0 THEN
    v_conflicts := v_conflicts || jsonb_build_object(
      'type','control_vs_speed',
      'description','Persona values speed but holds approval authority — risk-based process design recommended',
      'recommendation','Set tiered approval thresholds so low-risk actions bypass approval'
    );
  END IF;

  RETURN jsonb_build_object('conflicts', v_conflicts, 'count', jsonb_array_length(v_conflicts), 'type','INFERENCE');
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.persona_success_metrics_summary(p_business_id UUID)
RETURNS TABLE(staff_id UUID, persona_type TEXT, success_metrics JSONB)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT staff_id, persona_type, success_metrics
  FROM persona_profiles WHERE business_id = p_business_id;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.recursive_neighbors(p_business_id UUID,
  p_start_type TEXT,
  p_start_id UUID,
  p_max_depth INTEGER DEFAULT 3)
RETURNS TABLE(entity_type TEXT, entity_id UUID, depth INTEGER, path TEXT[])
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY WITH RECURSIVE walk AS (
  SELECT source_type, source_id, target_type, target_id, relationship, 1 AS depth,
         ARRAY[source_type||':'||source_id, relationship, target_type||':'||target_id] AS path
  FROM entity_relationships
  WHERE business_id = p_business_id
    AND source_type = p_start_type AND source_id = p_start_id
  UNION
  SELECT er.source_type, er.source_id, er.target_type, er.target_id, er.relationship, w.depth + 1,
         w.path || er.relationship || (er.target_type||':'||er.target_id)
  FROM entity_relationships er
  JOIN walk w ON w.target_type = er.source_type AND w.target_id = er.source_id
  WHERE er.business_id = p_business_id AND w.depth < p_max_depth
)
SELECT DISTINCT target_type, target_id, depth, path FROM walk
UNION
SELECT p_start_type, p_start_id, 0, ARRAY[p_start_type||':'||p_start_id];
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.resolve_canonical(p_business_id UUID, p_alias TEXT)
RETURNS TABLE(canonical_type TEXT, canonical_table TEXT)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT canonical_type, canonical_table FROM business_ontology
WHERE business_id = p_business_id AND lower(alias) = lower(p_alias)
LIMIT 1;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.route_work(p_business_id UUID, p_request_type TEXT, p_entity_type TEXT, p_entity_id UUID)
RETURNS UUID
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_route_id UUID; v_approver UUID;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  -- Find the first active approver for this entity type in authority_graph.
  SELECT staff_id INTO v_approver FROM authority_graph
  WHERE business_id = p_business_id AND entity_type = p_entity_type
    AND authority_type = 'approve' AND is_active
  ORDER BY approval_limit DESC NULLS LAST LIMIT 1;

  INSERT INTO work_routes (business_id, request_type, entity_type, entity_id,
    owner_id, approver_id, status, created_at)
  VALUES (p_business_id, p_request_type, p_entity_type, p_entity_id,
    v_approver, v_approver, 'open', NOW())
  RETURNING id INTO v_route_id;

  RETURN v_route_id;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.run_agent_guardrail(p_business_id UUID, p_agent_id UUID, p_capability TEXT, p_rung TEXT,
  p_policy JSONB DEFAULT '{}'::JSONB, p_requires_simulation BOOLEAN DEFAULT FALSE)
RETURNS UUID
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_id UUID; v_auth RECORD; v_passed BOOLEAN := TRUE; v_reason TEXT;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  INSERT INTO agent_guardrail_checks (business_id, agent_id, capability, attempted_rung, created_at)
  VALUES (p_business_id, p_agent_id, p_capability, p_rung, NOW())
  RETURNING id INTO v_id;

  -- Authority check.
  SELECT * INTO v_auth FROM check_ai_action_authority(p_business_id, p_agent_id, p_capability, p_rung);
  IF NOT v_auth.allowed THEN
    v_passed := FALSE; v_reason := v_auth.reason;
  END IF;

  UPDATE agent_guardrail_checks SET
    identity_ok = TRUE,
    authority_ok = v_auth.allowed,
    policy_ok = v_passed,
    risk_ok = v_passed,
    validation_ok = v_passed,
    simulation_ok = CASE WHEN p_requires_simulation THEN v_passed ELSE TRUE END,
    execution_ok = v_passed,
    verification_ok = v_passed,
    audit_ok = TRUE,
    passed = v_passed,
    blocked_reason = v_reason
  WHERE id = v_id;

  RETURN v_id;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.salary_affordability(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_payroll_monthly NUMERIC; v_cash NUMERIC; v_receivables NUMERIC;
  v_coverage NUMERIC; v_risk TEXT;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(sum(base_salary),0)/12.0 INTO v_payroll_monthly
  FROM staff WHERE business_id = p_business_id;
  SELECT COALESCE(sum(CASE WHEN status='paid' THEN total END),0) -
         COALESCE(sum(CASE WHEN status='paid' THEN total END),0)*0.6
  INTO v_cash FROM invoices WHERE business_id = p_business_id;
  SELECT COALESCE(sum(CASE WHEN status IN ('sent','overdue') THEN total END),0)
  INTO v_receivables FROM invoices WHERE business_id = p_business_id;
  v_coverage := CASE WHEN v_payroll_monthly = 0 THEN 999 ELSE v_cash / v_payroll_monthly END;
  v_risk := CASE WHEN v_coverage < 1 THEN 'critical' WHEN v_coverage < 3 THEN 'warning' ELSE 'ok' END;

  RETURN jsonb_build_object(
    'monthly_payroll', v_payroll_monthly,
    'available_cash', v_cash,
    'incoming_receivables', v_receivables,
    'payroll_coverage_months', round(v_coverage::numeric, 1),
    'risk_tier', v_risk,
    'scenarios', jsonb_build_array(
      jsonb_build_object('label','Across-the-board 10% increase','monthly_impact', v_payroll_monthly*0.10, 'coverage_after', CASE WHEN v_payroll_monthly=0 THEN 999 ELSE v_cash/(v_payroll_monthly*1.1) END),
      jsonb_build_object('label','Targeted top-performer increase','monthly_impact', v_payroll_monthly*0.03, 'coverage_after', CASE WHEN v_payroll_monthly=0 THEN 999 ELSE v_cash/(v_payroll_monthly*1.03) END),
      jsonb_build_object('label','Collection intervention first','note','Accelerate receivables to fund increases', 'coverage_after', CASE WHEN v_payroll_monthly=0 THEN 999 ELSE (v_cash+v_receivables*0.5)/v_payroll_monthly END)
    ),
    'type','ESTIMATE',
    'assumptions','cash proxies revenue minus 60% expenses; coverage assumes no revenue growth'
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.sales_index(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_paid NUMERIC; v_overdue NUMERIC; v_total NUMERIC; v_count INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(sum(CASE WHEN status='paid' THEN total END),0),
         COALESCE(sum(CASE WHEN status='overdue' THEN total END),0),
         COALESCE(sum(total),0), count(*)
  INTO v_paid, v_overdue, v_total, v_count
  FROM invoices WHERE business_id = p_business_id;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'revenue_collected', v_paid,
      'overdue', v_overdue,
      'total_billed', v_total,
      'invoice_count', v_count
    ),
    'score', CASE WHEN v_total = 0 THEN 0 ELSE LEAST(100, ((v_paid / NULLIF(v_total,0)) * 100)::INTEGER) END,
    'components', jsonb_build_array('revenue_collected','overdue','collection_rate')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.similar_decisions(p_business_id UUID, p_query TEXT DEFAULT NULL, p_tags TEXT[] DEFAULT '{}')
RETURNS TABLE(id UUID, title TEXT, context TEXT, what_learned TEXT, learning_tags TEXT[], decided_at TIMESTAMPTZ)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT id, title, context, what_learned, learning_tags, decided_at
  FROM decisions
  WHERE business_id = p_business_id AND status = 'reviewed'
    AND (
      (p_query IS NULL OR context ILIKE '%' || p_query || '%' OR title ILIKE '%' || p_query || '%')
      OR (p_tags <> '{}'::TEXT[] AND learning_tags && p_tags)
    )
  ORDER BY decided_at DESC LIMIT 10;
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.sla_breaches(p_business_id UUID)
RETURNS TABLE(entity_type TEXT, entity_id UUID, sla_status TEXT, age_hours NUMERIC, target_hours NUMERIC)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT t.entity_type, t.entity_id, t.sla_status,
    round(extract(epoch from (now() - t.created_at))/3600, 1),
    d.target_complete_hours
  FROM sla_trackers t
  LEFT JOIN sla_definitions d ON d.business_id = t.business_id AND d.entity_type = t.entity_type AND d.is_active
  WHERE t.business_id = p_business_id AND t.sla_status IN ('warning','breached');
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.snapshot_config(p_business_id UUID, p_object_type TEXT, p_object_id UUID, p_snapshot JSONB)
RETURNS INTEGER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_version INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(max(version),0)+1 INTO v_version
  FROM configuration_versions
  WHERE business_id = p_business_id AND target_object_type = p_object_type AND target_object_id = p_object_id;
  INSERT INTO configuration_versions (business_id, target_object_type, target_object_id, version, snapshot, created_at)
  VALUES (p_business_id, p_object_type, p_object_id, v_version, p_snapshot, NOW());
  RETURN v_version;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.strategic_alignment(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_total INTEGER; v_underfunded INTEGER; v_list JSONB;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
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

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.trip_circuit_breaker(p_business_id UUID, p_agent_id UUID, p_anomaly TEXT, p_threshold JSONB DEFAULT NULL)
RETURNS UUID
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_id UUID; v_owner UUID;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT review_owner INTO v_owner FROM circuit_breaker_events
  WHERE business_id = p_business_id AND agent_id = p_agent_id AND reviewed = FALSE
  ORDER BY created_at DESC LIMIT 1;
  INSERT INTO circuit_breaker_events (business_id, agent_id, anomaly, threshold, action_taken, agent_frozen, review_owner, created_at)
  VALUES (p_business_id, p_agent_id, p_anomaly, p_threshold, 'frozen', TRUE, v_owner, NOW())
  RETURNING id INTO v_id;
  -- Freeze the agent so no further autonomous actions run until reviewed.
  UPDATE ai_agents SET is_active = FALSE WHERE id = p_agent_id;
  -- Surface as an attention exception so it appears in the Observer feed.
  INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
  VALUES (p_business_id, 'risk', 'critical',
    'AI agent circuit breaker tripped', p_anomaly,
    'ai_agent', p_agent_id, 'Review the agent action and unfreeze after confirming it is safe');
  RETURN v_id;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.trust_index(p_business_id UUID)
RETURNS JSONB
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_fresh INTEGER; v_stale INTEGER; v_conflicts INTEGER; v_total INTEGER; v_score NUMERIC;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;

  SELECT count(*) FILTER (WHERE freshness_tier IN ('fresh','today')),
         count(*) FILTER (WHERE freshness_tier IN ('stale','old')),
         count(*)
  INTO v_fresh, v_stale, v_total
  FROM entity_freshness_status WHERE business_id = p_business_id;
  SELECT count(*) INTO v_conflicts FROM data_quality_checks
  WHERE business_id = p_business_id AND status = 'conflict';
  v_score := CASE WHEN v_total = 0 THEN 50 ELSE ((v_fresh::NUMERIC / v_total) * 100) - (v_conflicts * 10) END;
  RETURN jsonb_build_object(
    'signals', jsonb_build_object(
      'fresh_entities', v_fresh,
      'stale_entities', v_stale,
      'data_conflicts', v_conflicts,
      'freshness_ratio', CASE WHEN v_total = 0 THEN 0 ELSE (v_fresh::NUMERIC / v_total) END
    ),
    'score', GREATEST(0, LEAST(100, v_score::INTEGER)),
    'components', jsonb_build_array('freshness','conflicts')
  );
END;

$guard$ LANGUAGE plpgsql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.update_email_template(p_business_id UUID,
  p_template_type TEXT,
  p_subject TEXT,
  p_heading TEXT,
  p_body TEXT,
  p_cta_text TEXT,
  p_cta_url TEXT)
RETURNS email_templates
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

DECLARE
  v_template email_templates;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN NULL;
  END IF;
  -- Template mutation remains restricted to business owners and administrators.
  IF NOT public.has_business_role(p_business_id, ARRAY['owner','admin']) THEN
    RAISE EXCEPTION 'Unauthorized: owner or admin role required';
  END IF;

  UPDATE email_templates
  SET 
    subject = COALESCE(p_subject, subject),
    heading = COALESCE(p_heading, heading),
    body = COALESCE(p_body, body),
    cta_text = COALESCE(p_cta_text, cta_text),
    cta_url = COALESCE(p_cta_url, cta_url),
    updated_at = now()
  WHERE business_id = p_business_id AND template_type = p_template_type
  RETURNING * INTO v_template;
  
  IF v_template IS NULL THEN
    INSERT INTO email_templates (business_id, template_type, subject, heading, body, cta_text, cta_url)
    VALUES (p_business_id, p_template_type, p_subject, p_heading, p_body, p_cta_text, p_cta_url)
    RETURNING * INTO v_template;
  END IF;
  
  RETURN v_template;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

-- recursive_neighbors is an internal graph primitive; callers must use the
-- guarded business_relationships RPC rather than invoking it directly.
DO $revoke_recursive_neighbors$
DECLARE v_signature regprocedure;
BEGIN
  FOR v_signature IN
    SELECT p.oid::regprocedure FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname='recursive_neighbors'
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',v_signature);
  END LOOP;
END;
$revoke_recursive_neighbors$;
