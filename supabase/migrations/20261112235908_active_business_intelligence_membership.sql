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

CREATE OR REPLACE FUNCTION public.get_events_in_range(p_business_id UUID,
  p_start_date TIMESTAMPTZ,
  p_end_date TIMESTAMPTZ)
RETURNS TABLE(
  id UUID,
  title TEXT,
  description TEXT,
  event_type TEXT,
  start_time TIMESTAMPTZ,
  end_time TIMESTAMPTZ,
  all_day BOOLEAN,
  location TEXT,
  status TEXT,
  organizer_name TEXT
)
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $guard$

BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.user_id = auth.uid() AND s.business_id = p_business_id AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN;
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
    COALESCE(s.full_name, s.name) AS organizer_name
  FROM events e
  LEFT JOIN staff s ON s.id = e.organizer_id
  WHERE e.business_id = p_business_id
    AND (e.status IS NULL OR e.status <> 'cancelled')
    AND e.start_time >= p_start_date
    AND e.start_time <= p_end_date
  ORDER BY e.start_time ASC;
END;

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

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
