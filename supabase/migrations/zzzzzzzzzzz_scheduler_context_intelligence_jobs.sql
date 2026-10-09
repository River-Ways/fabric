-- zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql
--
-- ORDERING: this file must sort AFTER the zz_* guard closures. Those closures
-- run the generator in scripts/gen_rpc_tenant_guards.py over the whole schema
-- and re-declare every SECURITY DEFINER function that carries a business_id
-- param, mechanically re-inserting the bare membership guard. Applied before
-- them, this repair is silently overwritten on a fresh chain and the cron jobs
-- go back to no-oping. Named to sort last for the same reason
-- zzzzzzzzzz_reconcile_broken_zero_arg_membership_guards.sql is: it corrects
-- what that generator produced.
--
-- The scheduled intelligence jobs never ran.
--
-- compute_business_health, run_recommendation_rules, scan_data_quality and
-- scan_exceptions each open with the frontend membership guard
--
--   IF NOT EXISTS (SELECT 1 FROM public.get_current_staff()
--                  cs WHERE cs.business_id = p_business_id) THEN RETURN ...;
--
-- and get_current_staff() resolves the caller through auth.uid(). A pg_cron
-- run has no JWT, so auth.uid() is NULL, the guard was always satisfied, and
-- every job returned before doing any work. The damage was invisible because
-- the fan-out wrappers (scan_all_business_data_quality,
-- compute_all_business_health, run_all_recommendation_rules) incremented their
-- success counter unconditionally, so the platform reported "scanned" for
-- every business while business_health_scores, claims and self_audit_findings
-- were never refreshed.
--
-- Verified by direct call with no claims set (the pg_cron shape):
--   compute_business_health -> NULL, run_recommendation_rules -> 0 rows,
--   scan_data_quality -> 0 rows, scan_exceptions -> NULL,
-- while scan_all_business_data_quality still returned a non-zero count.
--
-- The fix distinguishes the two legitimate callers instead of removing the
-- guard. `is_scheduler_context()` is true only when the request carries no
-- browser identity: no JWT claims AND an effective role that is not
-- anon/authenticated. That admits pg_cron (role 'none') and service_role edge
-- functions, and continues to fail closed for every browser caller —
-- including an anon request that presents only an API key and so has no `sub`.

CREATE OR REPLACE FUNCTION public.is_scheduler_context()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $fn$
DECLARE
  v_jwt  TEXT;
  v_role TEXT;
BEGIN
  v_jwt := nullif(current_setting('request.jwt.claims', true), '');
  v_role := COALESCE(current_setting('role', true), '');

  -- A browser session always carries claims; PostgREST always sets the role to
  -- anon or authenticated. Both must take the membership path.
  IF v_jwt IS NOT NULL AND v_jwt <> '' AND v_jwt <> '{}' THEN
    RETURN FALSE;
  END IF;

  RETURN v_role NOT IN ('anon', 'authenticated');
END;
$fn$;

COMMENT ON FUNCTION public.is_scheduler_context() IS
  'True only for non-browser callers (pg_cron, service_role). Browser sessions always carry a JWT or the anon/authenticated role and therefore fail closed.';

REVOKE ALL ON FUNCTION public.is_scheduler_context() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_scheduler_context() TO service_role;

-- The four workers are re-declared below with their bodies preserved from the
-- live definitions and only the guard line changed. Bodies are copied from
-- pg_get_functiondef() so they stay byte-identical to what is deployed.

CREATE OR REPLACE FUNCTION public.compute_business_health(p_business_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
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
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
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

COMMENT ON FUNCTION public.compute_business_health(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.run_recommendation_rules(p_business_id uuid)
 RETURNS TABLE(rule_id text, issued_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$

DECLARE
  v_n INTEGER;
  v_today DATE := CURRENT_DATE;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN;
  END IF;

  -- FIN-AR-001: Receivables concentration — top customer > 40% of overdue.
  -- §21 guard: needs >= 5 overdue invoices.
  BEGIN
    WITH overdue AS (
      SELECT COALESCE(NULLIF(client_name,''),'Unknown') AS cust, SUM(total) AS amt, COUNT(*) AS n
      FROM invoices
      WHERE business_id = p_business_id AND lower(status)='overdue'
      GROUP BY COALESCE(NULLIF(client_name,''),'Unknown')
    ),
    totals AS (
      SELECT SUM(amt) AS total_amt, SUM(n) AS total_n FROM overdue
    )
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'FIN-AR-001', 'critical',
      'customer', NULL,
      o.cust || ' represents ' || round((o.amt / t.total_amt * 100)::numeric,0)
        || '% of your overdue receivables (' || to_char(o.amt, 'FM999,999,999')
        || ' across ' || o.n || ' invoice' || CASE WHEN o.n>1 THEN 's' ELSE '' END
        || '). Concentrating collection effort here has the highest recovery potential.',
      jsonb_build_object(
        'customer', o.cust,
        'overdue_amount', o.amt,
        'overdue_invoice_count', o.n,
        'total_overdue', t.total_amt,
        'concentration_pct', round((o.amt / t.total_amt * 100)::numeric,1),
        'period', 'point_in_time'),
      0.8,
      jsonb_build_object('amount', o.amt, 'description', 'Potential recovery if collected', 'metric_key', 'overdue_receivables')
    FROM overdue o, totals t
    WHERE t.total_n >= 5
      AND o.amt / t.total_amt > 0.40
      AND NOT has_open_recommendation(p_business_id, 'FIN-AR-001', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'FIN-AR-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'FIN-AR-001'; issued_count := 0; RETURN NEXT;
  END;

  -- FIN-AR-002: Per-customer overdue aging — customers with invoices overdue
  -- by > 30 days. §21 guard: at least 1 overdue invoice.
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'FIN-AR-002', 'warning',
      'customer', NULL,
      COALESCE(NULLIF(i.client_name,''),'A customer') || ' has '
        || COUNT(*) || ' invoice(s) overdue by more than 30 days totalling '
        || to_char(SUM(i.total), 'FM999,999,999')
        || '. The longer receivables age, the lower the recovery probability.',
      jsonb_build_object(
        'customer', COALESCE(NULLIF(i.client_name,''),'Unknown'),
        'overdue_invoice_count', COUNT(*),
        'overdue_amount', SUM(i.total),
        'oldest_due_date', MIN(i.due_date),
        'period', 'point_in_time'),
      0.85,
      jsonb_build_object('amount', SUM(i.total), 'description', 'Recoverable if collected promptly', 'metric_key', 'overdue_receivables')
    FROM invoices i
    WHERE i.business_id = p_business_id
      AND lower(i.status)='overdue'
      AND i.due_date IS NOT NULL
      AND i.due_date < v_today - 30
    GROUP BY COALESCE(NULLIF(i.client_name,''),'Unknown')
    HAVING NOT has_open_recommendation(p_business_id, 'FIN-AR-002', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'FIN-AR-002'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'FIN-AR-002'; issued_count := 0; RETURN NEXT;
  END;

  -- FIN-CF-001: Cash-flow negative trend — expenses > revenue over 90d.
  -- §21 guard: needs >= 14 days of cashflow history.
  BEGIN
    WITH cf AS (
      SELECT
        COALESCE(SUM(CASE WHEN type='income' THEN amount ELSE 0 END),0) AS inc,
        COALESCE(SUM(CASE WHEN type='expense' THEN amount ELSE 0 END),0) AS exp,
        COUNT(DISTINCT date) AS days
      FROM cashflow_entries
      WHERE business_id = p_business_id AND date >= v_today - 90
    )
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'FIN-CF-001', 'critical',
      'business', NULL,
      'Over the last 90 days, expenses (' || to_char(cf.exp,'FM999,999,999')
        || ') exceeded income (' || to_char(cf.inc,'FM999,999,999')
        || '), a net cash outflow of ' || to_char((cf.exp - cf.inc),'FM999,999,999')
        || '. Sustained outflows erode cash reserves; review major expense categories.',
      jsonb_build_object(
        'income_90d', cf.inc, 'expense_90d', cf.exp,
        'net_90d', cf.inc - cf.exp, 'days_of_history', cf.days,
        'period', 'trailing_90d'),
      0.8,
      jsonb_build_object('amount', cf.exp - cf.inc, 'description', 'Cash burn to arrest', 'metric_key', 'revenue_collected')
    FROM cf
    WHERE cf.days >= 14 AND cf.exp > cf.inc
      AND NOT has_open_recommendation(p_business_id, 'FIN-CF-001', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'FIN-CF-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'FIN-CF-001'; issued_count := 0; RETURN NEXT;
  END;

  -- SAL-CONV-001: Sales pipeline stagnation — deals stuck in the same stage
  -- > 21 days. §21 guard: needs >= 1 open deal.
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'SAL-CONV-001', 'warning',
      'deal', d.id,
      'Deal "' || d.title || '" has been in the ' || d.stage
        || ' stage for ' || extract(day from now() - d.updated_at)
        || ' days. Deals that stagnate rarely close; a follow-up may recover '
        || to_char(d.value, 'FM999,999,999') || ' in pipeline value.',
      jsonb_build_object(
        'deal_id', d.id, 'deal_title', d.title, 'stage', d.stage,
        'value', d.value, 'days_in_stage', extract(day from now() - d.updated_at),
        'owner_id', d.owner_id, 'period', 'point_in_time'),
      0.7,
      jsonb_build_object('amount', d.value, 'description', 'Pipeline value at risk', 'metric_key', 'pipeline_value')
    FROM deals d
    WHERE d.business_id = p_business_id
      AND lower(d.stage) NOT IN ('won','lost','closed_won','closed-won','closed-lost')
      AND d.updated_at < now() - interval '21 days'
      AND NOT has_open_recommendation(p_business_id, 'SAL-CONV-001', d.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'SAL-CONV-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'SAL-CONV-001'; issued_count := 0; RETURN NEXT;
  END;

  -- INV-001: Low-stock reorder — products at/below reorder threshold.
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'INV-001', 'warning',
      'product', p.id,
      'Stock for "' || p.name || '" is at ' || p.stock || ' units (reorder level '
        || COALESCE(p.low_stock_threshold,0) || '). A stock-out would interrupt sales of this item.',
      jsonb_build_object(
        'product_id', p.id, 'product_name', p.name, 'sku', p.sku,
        'current_stock', p.stock, 'reorder_level', p.low_stock_threshold,
        'unit_cost', p.cost, 'period', 'point_in_time'),
      0.9,
      jsonb_build_object('description', 'Avoid stock-out; create a purchase order', 'metric_key', 'inventory_low_count')
    FROM products p
    WHERE p.business_id = p_business_id
      AND p.stock <= COALESCE(p.low_stock_threshold, 0)
      AND NOT has_open_recommendation(p_business_id, 'INV-001', p.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'INV-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'INV-001'; issued_count := 0; RETURN NEXT;
  END;

  -- CUST-001: Customer inactivity — customers with no invoice in > 90 days who
  -- previously had invoices. §21 guard: customer must have >= 2 historical
  -- invoices (so "inactivity" is meaningful, not a one-off buyer).
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'CUST-001', 'info',
      'customer', c.id,
      COALESCE(c.name,'A customer') || ' has not been invoiced in '
        || extract(day from now() - last_inv.last_at) || ' days, though they had '
        || last_inv.n || ' prior invoice(s) totalling '
        || to_char(last_inv.total, 'FM999,999,999')
        || '. A check-in may recover a recurring relationship.',
      jsonb_build_object(
        'customer_id', c.id, 'customer_name', c.name,
        'last_invoice_at', last_inv.last_at,
        'prior_invoice_count', last_inv.n,
        'prior_invoice_total', last_inv.total,
        'inactive_days', extract(day from now() - last_inv.last_at),
        'period', 'point_in_time'),
      0.6,
      jsonb_build_object('description', 'Potential repeat business recovery', 'metric_key', 'customer_count')
    FROM contacts c
    JOIN LATERAL (
      SELECT MAX(inv.created_at) AS last_at, COUNT(*) AS n, SUM(inv.total) AS total
      FROM invoices inv
      WHERE inv.business_id = p_business_id
        AND COALESCE(NULLIF(inv.client_name,''), inv.client_email) = COALESCE(NULLIF(c.name,''), c.email)
    ) last_inv ON true
    WHERE c.business_id = p_business_id
      AND c.name IS NOT NULL AND c.name <> ''
      AND last_inv.n >= 2
      AND last_inv.last_at < now() - interval '90 days'
      AND NOT has_open_recommendation(p_business_id, 'CUST-001', c.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'CUST-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'CUST-001'; issued_count := 0; RETURN NEXT;
  END;

  -- OPS-001: Task overload — a staff member with > 8 open tasks.
  -- §21 guard: staff must have >= 8 open tasks (meaningful overload).
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'OPS-001', 'warning',
      'staff', s.id,
      COALESCE(s.name, s.full_name, 'A team member') || ' has ' || open_cnt.n
        || ' open tasks, which is above the typical workload. Reassigning or '
        || 'reprioritising may reduce the risk of overdue work.',
      jsonb_build_object(
        'staff_id', s.id, 'open_task_count', open_cnt.n,
        'overdue_count', open_cnt.overdue,
        'period', 'point_in_time'),
      0.65,
      jsonb_build_object('description', 'Reduce overload risk', 'metric_key', 'task_overdue_count')
    FROM staff s
    JOIN LATERAL (
      SELECT COUNT(*) AS n,
        COUNT(*) FILTER (WHERE t.due_date IS NOT NULL AND t.due_date < v_today) AS overdue
      FROM tasks t
      WHERE t.business_id = p_business_id
        AND t.assignee_id = s.id
        AND lower(t.status) NOT IN ('done','completed','cancelled','canceled')
    ) open_cnt ON true
    WHERE s.business_id = p_business_id
      AND open_cnt.n >= 8
      AND NOT has_open_recommendation(p_business_id, 'OPS-001', s.id)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'OPS-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'OPS-001'; issued_count := 0; RETURN NEXT;
  END;

  -- DQ-001: Data-quality blocking intelligence — if scan_data_quality found
  -- critical issues, recommend running the data-quality review. Refers to the
  -- findings written by 089. §21 guard: >= 1 critical finding.
  BEGIN
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'DQ-001', 'warning',
      'business', NULL,
      dq.cnt || ' critical data-quality issue(s) were found (e.g. negative '
        || 'invoice totals, unreconciled payments). These can corrupt '
        || 'metrics and intelligence; reviewing them improves every number '
        || 'Avenize shows you.',
      jsonb_build_object(
        'critical_count', dq.cnt,
        'total_findings', dq.total,
        'period', 'point_in_time'),
      0.9,
      jsonb_build_object('description', 'Improve metric reliability', 'metric_key', 'data_quality_score')
    FROM (
      SELECT COUNT(*) FILTER (WHERE severity='critical') AS cnt,
             COUNT(*) AS total
      FROM self_audit_findings
      WHERE business_id = p_business_id AND audit_dimension='data_quality' AND resolved=false
    ) dq
    WHERE dq.cnt >= 1
      AND NOT has_open_recommendation(p_business_id, 'DQ-001', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'DQ-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'DQ-001'; issued_count := 0; RETURN NEXT;
  END;

  RETURN;
END;

$function$;

COMMENT ON FUNCTION public.run_recommendation_rules(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.scan_data_quality(p_business_id uuid)
 RETURNS TABLE(category text, found integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$

DECLARE
  v_n INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN;
  END IF;

  -- 1. Orphaned invoice: no client name AND no deal link.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'orphaned_invoice', 'warning',
      'Invoice has no linked customer',
      'Invoice ' || COALESCE(invoice_number, left(id::TEXT,8)) || ' has no client name and no deal link, so customer exposure cannot be measured.',
      'invoice', id, 'Associate this invoice with a valid customer or deal.'
    FROM invoices
    WHERE business_id = p_business_id
      AND COALESCE(client_name,'') = ''
      AND deal_id IS NULL
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'orphaned_invoice'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 2. Missing due date on a sent/overdue invoice.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'missing_due_date', 'warning',
      'Invoice has no due date',
      'Invoice ' || COALESCE(invoice_number, left(id::TEXT,8)) || ' is ' || status || ' but has no due date; overdue tracking is unreliable.',
      'invoice', id, 'Set a due date so aging and reminders work.'
    FROM invoices
    WHERE business_id = p_business_id
      AND lower(status) IN ('sent','overdue') AND due_date IS NULL
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'missing_due_date'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 3. Negative / impossible money values.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'invalid_amount', 'critical',
      'Invoice total is negative',
      'Invoice ' || COALESCE(invoice_number, left(id::TEXT,8)) || ' has total ' || total || '. Negative invoiced amounts are impossible.',
      'invoice', id, 'Correct the invoice total.'
    FROM invoices
    WHERE business_id = p_business_id AND total < 0
    ON CONFLICT DO NOTHING;
    category := 'invalid_amount'; found := 0;
    GET DIAGNOSTICS v_n = ROW_COUNT; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 4. Deal with no owner or non-positive value.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'incomplete_deal', 'warning',
      'Open deal has no owner',
      'Deal "' || title || '" (stage ' || COALESCE(stage,'?') || ') has no owner, so sales attribution cannot be computed.',
      'deal', id, 'Assign an owner to this deal.'
    FROM deals
    WHERE business_id = p_business_id AND owner_id IS NULL
      AND lower(stage) NOT IN ('won','lost','closed_won','closed-won','closed-lost')
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'incomplete_deal'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 5. Task missing assignee.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'unassigned_task', 'info',
      'Task has no assignee',
      'Task "' || title || '" has no assignee, so capacity and ownership intelligence cannot attribute it.',
      'task', id, 'Assign the task or close it.'
    FROM tasks
    WHERE business_id = p_business_id AND assignee_id IS NULL
      AND lower(status) NOT IN ('done','completed','cancelled','canceled')
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'unassigned_task'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 6. Stale entity: no business event touching it in >30 days. Uses the
  -- entity_freshness_status VIEW (freshness_tier is computed there, not on
  -- the base table) with a last_event_at fallback.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'stale_entity', 'info',
      INITCAP(entity_type) || ' has had no activity in 30+ days',
      'No business event has touched this ' || entity_type || ' recently. It may be abandoned or needing a follow-up.',
      entity_type, entity_id, 'Review whether this record is still relevant or needs a follow-up.'
    FROM entity_freshness_status
    WHERE business_id = p_business_id
      AND freshness_tier IN ('stale','old')
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'stale_entity'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 7. Duplicate contacts (same name within the business).
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'duplicate_contact', 'warning',
      'Duplicate customer name',
      'Customer "' || name || '" appears ' || cnt || ' times. Duplicates split revenue and skew customer intelligence.',
      'contact', MIN(id),
      'Merge the duplicate contacts into one record.'
    FROM (
      SELECT name, MIN(id) AS id, COUNT(*) AS cnt
      FROM contacts WHERE business_id = p_business_id AND name IS NOT NULL AND name <> ''
      GROUP BY name HAVING COUNT(*) > 1
    ) d
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'duplicate_contact'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- 8. Unreconciled payment: a successful payment with no linked invoice.
  BEGIN
    INSERT INTO self_audit_findings (business_id, audit_dimension, category, severity, title, detail, entity_type, entity_id, suggested_remediation)
    SELECT p_business_id, 'data_quality', 'unreconciled_payment', 'warning',
      'Successful payment not linked to an invoice',
      'Payment ' || COALESCE(reference, left(id::TEXT,8)) || ' of ' || amount || ' has no linked invoice; revenue attribution may be incomplete.',
      'payment', id, 'Link this payment to the correct invoice.'
    FROM payments
    WHERE business_id = p_business_id
      AND lower(status) IN ('successful','paid','completed','success')
      AND invoice_id IS NULL
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    category := 'unreconciled_payment'; found := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  -- Summary row into data_quality_checks (reconciliation view) — overall score.
  BEGIN
    INSERT INTO data_quality_checks (business_id, metric, sources, status, max_delta, resolution_hint)
    SELECT p_business_id, 'data_quality_scan',
      jsonb_build_object(
        'orphaned_invoices', (SELECT count(*) FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality' AND category='orphaned_invoice'),
        'invalid_amounts', (SELECT count(*) FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality' AND category='invalid_amount'),
        'unassigned_tasks', (SELECT count(*) FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality' AND category='unassigned_task'),
        'duplicate_contacts', (SELECT count(*) FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality' AND category='duplicate_contact')
      ),
      CASE WHEN EXISTS (
        SELECT 1 FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality' AND severity='critical'
      ) THEN 'conflict' WHEN EXISTS (
        SELECT 1 FROM self_audit_findings WHERE business_id = p_business_id AND audit_dimension='data_quality'
      ) THEN 'stale' ELSE 'ok' END,
      NULL,
      'Run scan_data_quality periodically; resolve findings in the Data Quality view.'
    ON CONFLICT DO NOTHING;
  EXCEPTION WHEN OTHERS THEN NULL; END;

  RETURN;
END;

$function$;

COMMENT ON FUNCTION public.scan_data_quality(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.scan_exceptions(p_business_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$

DECLARE
  v_count INTEGER := 0; r RECORD;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN NULL;
  END IF;

  -- Overdue invoices
  FOR r IN SELECT id, total, due_date FROM invoices
    WHERE business_id = p_business_id AND status = 'overdue'
  LOOP
    INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'finance', 'critical',
      'Overdue invoice', CONCAT('Invoice overdue by ', CURRENT_DATE - r.due_date, ' days, ', r.total),
      'invoice', r.id, 'Follow up with the customer or send a reminder')
    ON CONFLICT DO NOTHING;
    v_count := v_count + 1;
  END LOOP;

  -- Low stock products
  FOR r IN SELECT id, name, stock, low_stock_threshold FROM products
    WHERE business_id = p_business_id AND stock <= COALESCE(low_stock_threshold,0)
  LOOP
    INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'inventory', 'warning',
      'Low stock', CONCAT(r.name, ' at ', r.stock, ' units (reorder at ', COALESCE(r.low_stock_threshold,0), ')'),
      'product', r.id, 'Create a purchase order to restock')
    ON CONFLICT DO NOTHING;
    v_count := v_count + 1;
  END LOOP;

  -- Overdue tasks
  FOR r IN SELECT id, title, due_date FROM tasks
    WHERE business_id = p_business_id AND status IN ('todo','in_progress') AND due_date < CURRENT_DATE
  LOOP
    INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'operations', 'warning',
      'Task overdue', CONCAT(r.title, ' was due ', r.due_date),
      'task', r.id, 'Reassign, re-baseline, or complete the task')
    ON CONFLICT DO NOTHING;
    v_count := v_count + 1;
  END LOOP;

  -- Unpaid payroll runs
  FOR r IN SELECT id, total_net, status FROM payroll_runs
    WHERE business_id = p_business_id AND status IN ('draft','calculated') AND total_net > 0
  LOOP
    INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'people', 'critical',
      'Payroll not paid', CONCAT('Payroll run ', r.status, ' totaling ', r.total_net, ' is not yet paid'),
      'payroll_run', r.id, 'Approve and fund payroll before the pay date')
    ON CONFLICT DO NOTHING;
    v_count := v_count + 1;
  END LOOP;

  -- Mark resolved: exceptions whose underlying record no longer matches.
  UPDATE attention_exceptions ae SET resolved = TRUE
  WHERE business_id = p_business_id AND resolved = FALSE
    AND NOT EXISTS (
      SELECT 1 FROM invoices i WHERE i.id = ae.entity_id AND i.status = 'overdue'
    ) AND ae.domain = 'finance';
  UPDATE attention_exceptions ae SET resolved = TRUE
  WHERE business_id = p_business_id AND resolved = FALSE
    AND NOT EXISTS (
      SELECT 1 FROM products p WHERE p.id = ae.entity_id AND p.stock <= COALESCE(p.low_stock_threshold,0)
    ) AND ae.domain = 'inventory';
  UPDATE attention_exceptions ae SET resolved = TRUE
  WHERE business_id = p_business_id AND resolved = FALSE
    AND NOT EXISTS (
      SELECT 1 FROM tasks t WHERE t.id = ae.entity_id AND t.status IN ('todo','in_progress') AND t.due_date < CURRENT_DATE
    ) AND ae.domain = 'operations';
  UPDATE attention_exceptions ae SET resolved = TRUE
  WHERE business_id = p_business_id AND resolved = FALSE
    AND NOT EXISTS (
      SELECT 1 FROM payroll_runs pr WHERE pr.id = ae.entity_id AND pr.status IN ('draft','calculated')
    ) AND ae.domain = 'people';

  RETURN v_count;
END;

$function$;

COMMENT ON FUNCTION public.scan_exceptions(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.refresh_business_metrics(p_business_id uuid)
 RETURNS TABLE(metric_key text, status text, sample_size integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
-- The OUT parameter `status` is in scope for the whole body, so every bare
-- `status` in the metric queries below was ambiguous (42702) against
-- invoices.status / tasks.status / projects.status. Because the per-metric
-- EXCEPTION block reports a swallowed failure as the string 'error', all 20
-- metrics failed silently and kpi_metrics stayed empty. Prefer the column.
#variable_conflict use_column

DECLARE
  v_now TIMESTAMPTZ := NOW();
  v_today DATE := CURRENT_DATE;
  v_period_end DATE := v_today;
  v_prev_end DATE := v_today - 1;
  v_cur_start DATE;
  v_prev_start DATE;
  v_def RECORD;
  v_val NUMERIC; v_prev NUMERIC; v_n INTEGER; v_src JSONB;
  v_conf TEXT;
  v_90 DATE := v_today - 90;
  v_180 DATE := v_today - 180;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN;
  END IF;

  FOR v_def IN SELECT * FROM metric_definitions WHERE is_active LOOP
    v_val := NULL; v_prev := NULL; v_n := 0; v_src := '{}'::JSONB; v_conf := NULL;
    BEGIN
      -- Point-in-time vs trailing-window periods.
      IF v_def.period = 'point_in_time' THEN
        v_cur_start := v_today; v_prev_start := v_today - 1; v_prev_end := v_today - 1;
      ELSIF v_def.period = 'trailing_30d' THEN
        v_cur_start := v_today - 30; v_prev_start := v_today - 60; v_prev_end := v_today - 31;
      ELSIF v_def.period = 'trailing_365d' THEN
        v_cur_start := v_today - 365; v_prev_start := v_today - 730; v_prev_end := v_today - 366;
      ELSIF v_def.period = 'all_time' THEN
        v_cur_start := DATE '1900-01-01'; v_prev_start := DATE '1900-01-01'; v_prev_end := DATE '1900-01-01';
      ELSE -- trailing_90d
        v_cur_start := v_90; v_prev_start := v_180; v_prev_end := v_today - 91;
      END IF;

      -- ---- per-metric calculation (current + previous + sample) ----
      IF v_def.key = 'revenue_collected' THEN
        SELECT COALESCE(SUM(total),0), COUNT(*) INTO v_val, v_n
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) = 'paid' AND created_at::date >= v_cur_start;
        SELECT COALESCE(SUM(total),0) INTO v_prev
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) = 'paid'
          AND created_at::date >= v_prev_start AND created_at::date <= v_prev_end;

      ELSIF v_def.key = 'revenue_billed' THEN
        SELECT COALESCE(SUM(total),0), COUNT(*) INTO v_val, v_n
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) IN ('sent','overdue','paid') AND created_at::date >= v_cur_start;
        SELECT COALESCE(SUM(total),0) INTO v_prev
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) IN ('sent','overdue','paid')
          AND created_at::date >= v_prev_start AND created_at::date <= v_prev_end;

      ELSIF v_def.key = 'receivables_outstanding' THEN
        SELECT COALESCE(SUM(total),0), COUNT(*) INTO v_val, v_n
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) IN ('sent','overdue');

      ELSIF v_def.key = 'overdue_receivables' THEN
        SELECT COALESCE(SUM(total),0), COUNT(*) INTO v_val, v_n
        FROM invoices WHERE business_id = p_business_id AND lower(status) = 'overdue';

      ELSIF v_def.key = 'overdue_receivables_pct' THEN
        SELECT COALESCE(SUM(CASE WHEN lower(status)='overdue' THEN total ELSE 0 END),0),
               COALESCE(SUM(CASE WHEN lower(status) IN ('sent','overdue') THEN total ELSE 0 END),0),
               COUNT(*) INTO v_val, v_prev, v_n
        FROM invoices WHERE business_id = p_business_id;
        IF v_prev > 0 THEN v_val := (v_val / v_prev) * 100; ELSE v_val := NULL; END IF;
        v_prev := NULL;

      ELSIF v_def.key = 'collection_rate' THEN
        SELECT COALESCE(SUM(CASE WHEN lower(status)='paid' THEN total ELSE 0 END),0),
               COALESCE(SUM(total),0), COUNT(*) INTO v_val, v_prev, v_n
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) IN ('sent','overdue','paid') AND created_at::date >= v_cur_start;
        IF v_prev > 0 THEN v_val := (v_val / v_prev) * 100; ELSE v_val := NULL; END IF;
        v_prev := NULL;

      ELSIF v_def.key = 'avg_collection_period_days' THEN
        SELECT COALESCE(AVG(EXTRACT(EPOCH FROM (p.created_at - i.created_at))/86400),0), COUNT(*)
        INTO v_val, v_n
        FROM payments p JOIN invoices i ON i.id = p.invoice_id
        WHERE i.business_id = p_business_id
          AND lower(p.status) IN ('successful','paid','completed','success')
          AND p.created_at::date >= v_cur_start;

      ELSIF v_def.key = 'pipeline_value' THEN
        SELECT COALESCE(SUM(value),0), COUNT(*) INTO v_val, v_n
        FROM deals WHERE business_id = p_business_id
          AND lower(stage) NOT IN ('won','lost','closed_won','closed-won');

      ELSIF v_def.key = 'win_rate' THEN
        SELECT COUNT(*) FILTER (WHERE lower(stage) IN ('won','closed_won','closed-won')),
               COUNT(*) FILTER (WHERE lower(stage) IN ('won','lost','closed_won','closed-won','closed-lost')),
               COUNT(*) FILTER (WHERE lower(stage) IN ('won','lost','closed_won','closed-won','closed-lost'))
        INTO v_val, v_prev, v_n
        FROM deals WHERE business_id = p_business_id
          AND lower(stage) IN ('won','lost','closed_won','closed-won','closed-lost')
          AND created_at::date >= v_cur_start;
        IF v_n > 0 THEN v_val := (v_val / v_n) * 100; ELSE v_val := NULL; END IF;
        v_prev := NULL;

      ELSIF v_def.key = 'avg_deal_value' THEN
        SELECT COALESCE(AVG(value),0), COUNT(*) INTO v_val, v_n
        FROM deals WHERE business_id = p_business_id
          AND lower(stage) IN ('won','closed_won','closed-won')
          AND created_at::date >= v_cur_start;
        SELECT COALESCE(AVG(value),0) INTO v_prev
        FROM deals WHERE business_id = p_business_id
          AND lower(stage) IN ('won','closed_won','closed-won')
          AND created_at::date >= v_prev_start AND created_at::date <= v_prev_end;

      ELSIF v_def.key = 'sales_cycle_days' THEN
        SELECT COALESCE(AVG(EXTRACT(EPOCH FROM (updated_at - created_at))/86400),0), COUNT(*)
        INTO v_val, v_n
        FROM deals WHERE business_id = p_business_id
          AND lower(stage) IN ('won','closed_won','closed-won')
          AND created_at::date >= v_cur_start;

      ELSIF v_def.key = 'revenue_concentration_top1' THEN
        SELECT COALESCE(MAX(c.total) / NULLIF(SUM(c.total),0) * 100, 0), COUNT(*)
        INTO v_val, v_n
        FROM (
          SELECT COALESCE(NULLIF(client_name,''), 'unknown') AS cust, SUM(total) AS total
          FROM invoices WHERE business_id = p_business_id
            AND lower(status) IN ('sent','overdue','paid') AND created_at::date >= v_cur_start
          GROUP BY COALESCE(NULLIF(client_name,''), 'unknown')
        ) c;

      ELSIF v_def.key = 'customer_count' THEN
        SELECT COUNT(DISTINCT COALESCE(NULLIF(client_name,''), client_email)) INTO v_val
        FROM invoices WHERE business_id = p_business_id
          AND lower(status) IN ('sent','overdue','paid') AND created_at::date >= v_cur_start;
        v_n := v_val;

      ELSIF v_def.key = 'task_completion_rate' THEN
        SELECT COUNT(*) FILTER (WHERE lower(status) IN ('done','completed')),
               COUNT(*)
        INTO v_val, v_n
        FROM tasks WHERE business_id = p_business_id
          AND created_at::date >= v_cur_start;
        IF v_n > 0 THEN v_val := (v_val / v_n) * 100; ELSE v_val := NULL; END IF;

      ELSIF v_def.key = 'task_overdue_count' THEN
        SELECT COUNT(*), COUNT(*) INTO v_val, v_n
        FROM tasks WHERE business_id = p_business_id
          AND lower(status) IN ('todo','in_progress') AND due_date IS NOT NULL AND due_date < v_today;

      ELSIF v_def.key = 'inventory_low_count' THEN
        SELECT COUNT(*), COUNT(*) INTO v_val, v_n
        FROM products WHERE business_id = p_business_id
          AND stock <= COALESCE(low_stock_threshold, 0);

      ELSIF v_def.key = 'inventory_turnover_proxy' THEN
        SELECT COUNT(DISTINCT ti.product_id), COUNT(*) INTO v_val, v_n
        FROM transaction_items ti
        JOIN transactions t ON t.id = ti.transaction_id
        WHERE t.business_id = p_business_id
          AND lower(t.type) IN ('sale','return')
          AND t.created_at::date >= v_cur_start;

      ELSIF v_def.key = 'headcount' THEN
        SELECT COUNT(*), COUNT(*) INTO v_val, v_n
        FROM staff WHERE business_id = p_business_id;

      ELSIF v_def.key = 'project_active_count' THEN
        SELECT COUNT(*), COUNT(*) INTO v_val, v_n
        FROM projects WHERE business_id = p_business_id AND lower(status) = 'active';

      ELSIF v_def.key = 'data_quality_score' THEN
        SELECT COUNT(*) FILTER (WHERE client_name IS NOT NULL AND client_name <> '' AND due_date IS NOT NULL),
               COUNT(*)
        INTO v_val, v_n
        FROM invoices WHERE business_id = p_business_id;
        IF v_n > 0 THEN v_val := (v_val / v_n) * 100; ELSE v_val := NULL; END IF;
      END IF;

      -- Confidence / insufficient-data classification (§10/§21).
      IF v_n IS NULL OR v_n = 0 THEN
        v_val := NULL; v_conf := 'insufficient';
      ELSIF v_n < v_def.min_sample THEN
        v_val := NULL; v_conf := 'insufficient';
      ELSIF v_n < v_def.min_sample * 2 THEN
        v_conf := 'low';
      ELSIF v_n < v_def.min_sample * 5 THEN
        v_conf := 'medium';
      ELSE
        v_conf := 'high';
      END IF;

      -- Idempotent upsert into kpi_metrics.
      INSERT INTO kpi_metrics (
        business_id, metric_key, name, category, unit, data_source,
        current_value, previous_value, change_value, change_percent,
        sample_size, confidence, period_start, period_end,
        source_detail, last_calculated_at, query_definition
      ) VALUES (
        p_business_id, v_def.key, v_def.name, v_def.category, v_def.unit, v_def.sources::TEXT,
        v_val, v_prev,
        CASE WHEN v_val IS NOT NULL AND v_prev IS NOT NULL THEN v_val - v_prev END,
        CASE WHEN v_val IS NOT NULL AND v_prev IS NOT NULL AND v_prev <> 0
          THEN round(((v_val - v_prev) / abs(v_prev) * 100)::numeric, 2) END,
        v_n, v_conf, v_cur_start, v_period_end,
        jsonb_build_object('sources', v_def.sources, 'formula', v_def.formula, 'period', v_def.period),
        v_now, jsonb_build_object('version', v_def.version)
      )
      ON CONFLICT (business_id, metric_key, period_end)
      DO UPDATE SET
        current_value = EXCLUDED.current_value,
        previous_value = EXCLUDED.previous_value,
        change_value = EXCLUDED.change_value,
        change_percent = EXCLUDED.change_percent,
        sample_size = EXCLUDED.sample_size,
        confidence = EXCLUDED.confidence,
        period_start = EXCLUDED.period_start,
        source_detail = EXCLUDED.source_detail,
        last_calculated_at = EXCLUDED.last_calculated_at,
        data_source = EXCLUDED.data_source;

      metric_key := v_def.key;
      status := v_conf;
      sample_size := COALESCE(v_n, 0);
      RETURN NEXT;

    EXCEPTION WHEN OTHERS THEN
      -- A single broken metric never aborts the refresh, never corrupts
      -- business data, and never blocks operations (§24). Report + continue.
      metric_key := v_def.key;
      status := 'error';
      sample_size := 0;
      RETURN NEXT;
    END;
  END LOOP;
  RETURN;
END;

$function$;

COMMENT ON FUNCTION public.refresh_business_metrics(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.sync_kr_from_metric(p_business_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$

DECLARE v_n INTEGER := 0;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN NULL;
  END IF;

  UPDATE key_results kr
  SET current_value = km.current_value,
      updated_at = NOW()
  FROM kpi_metrics km
  WHERE kr.business_id = p_business_id
    AND kr.metric_key = km.metric_key
    AND km.business_id = p_business_id
    AND km.metric_key IS NOT NULL
    AND km.current_value IS NOT NULL
    -- Only the latest period per metric_key.
    AND km.period_end = (
      SELECT MAX(k2.period_end) FROM kpi_metrics k2
      WHERE k2.business_id = km.business_id AND k2.metric_key = km.metric_key
    );
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END;

$function$;

COMMENT ON FUNCTION public.sync_kr_from_metric(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';

CREATE OR REPLACE FUNCTION public.run_behavior_recommendation_rules(p_business_id uuid)
 RETURNS TABLE(rule_id text, issued_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$

DECLARE
  v_n INTEGER;
BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id)
     AND NOT public.is_scheduler_context() THEN
    RETURN;
  END IF;

  -- USAGE-001 (#17): Modules selected but never used in 30 days.
  -- "You selected X at setup but your team hasn't used it. Consider removing
  -- it to simplify your workspace, or explore why it isn't sticking."
  BEGIN
    WITH selected_unused AS (
      SELECT unnest(COALESCE(uws.selected_tools, '{}'::TEXT[])) AS module_key
      FROM user_workspace_selections uws
      WHERE uws.business_id = p_business_id
        AND uws.selection_completed = true
      EXCEPT
      SELECT DISTINCT ue.module_key
      FROM usage_events ue
      WHERE ue.business_id = p_business_id
        AND ue.occurred_at >= NOW() - INTERVAL '30 days'
    )
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'USAGE-001', 'info',
      'module', NULL,
      'You selected "' || su.module_key || '" during setup, but your team has
        not used it in the last 30 days. Consider removing it from your workspace
        to reduce clutter, or explore why it isn''t being adopted.',
      jsonb_build_object('module_key', su.module_key, 'days_unused', 30,
        'source', 'workspace_selection_vs_usage_events'),
      0.6,
      jsonb_build_object('description', 'Simpler workspace, less clutter')
    FROM selected_unused su
    WHERE NOT has_open_recommendation(p_business_id, 'USAGE-001', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'USAGE-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'USAGE-001'; issued_count := 0; RETURN NEXT;
  END;

  -- USAGE-002 (#17): Workflow abandonment — a workflow with > 50% abandonment.
  -- "Your team started N quote workflows but only completed M. Review where
  -- they stall." §21 guard: >= 3 starts (enough to call it a pattern).
  BEGIN
    WITH wf_stats AS (
      SELECT
        ue.context->>'workflow' AS wf,
        COUNT(*) FILTER (WHERE ue.action = 'workflow_start') AS started,
        COUNT(*) FILTER (WHERE ue.action = 'workflow_complete') AS completed
      FROM usage_events ue
      WHERE ue.business_id = p_business_id
        AND ue.occurred_at >= NOW() - INTERVAL '30 days'
        AND ue.action IN ('workflow_start', 'workflow_complete')
        AND ue.context ? 'workflow'
      GROUP BY ue.context->>'workflow'
    )
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'USAGE-002', 'warning',
      'workflow', NULL,
      'Your team started ' || ws.started || ' "' || ws.wf || '" workflow'
        || CASE WHEN ws.started>1 THEN 's' ELSE '' END
        || ' but only completed ' || ws.completed || ' ('
        || ROUND((ws.completed::NUMERIC / ws.started * 100)::numeric,0)
        || '%). Reviewing where they stall can recover this effort.',
      jsonb_build_object('workflow', ws.wf, 'started', ws.started,
        'completed', ws.completed,
        'abandonment_pct', ROUND(((1 - ws.completed::NUMERIC / ws.started) * 100)::numeric,1)),
      0.65,
      jsonb_build_object('description', 'Recovered workflow effort')
    FROM wf_stats ws
    WHERE ws.started >= 3 AND ws.completed::NUMERIC / ws.started < 0.5
      AND NOT has_open_recommendation(p_business_id, 'USAGE-002', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'USAGE-002'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'USAGE-002'; issued_count := 0; RETURN NEXT;
  END;

  -- SECTOR-001 (#16/#17): A module popular in your sector that you haven't enabled.
  -- "80% of businesses in your sector use [module], but you haven't enabled it."
  -- §21 guard: sector sample >= 5 businesses (small sectors suppressed — honest).
  BEGIN
    WITH my_industry AS (
      SELECT COALESCE(b.industry, 'unspecified') AS ind
      FROM businesses b WHERE b.id = p_business_id
    ),
    sector_selected AS (
      SELECT unnest(COALESCE(uws.selected_tools, '{}'::TEXT[])) AS module_key
      FROM user_workspace_selections uws
      JOIN businesses b ON b.id = uws.business_id
      JOIN my_industry mi ON COALESCE(b.industry, 'unspecified') = mi.ind
    ),
    sector_total AS (
      SELECT COUNT(DISTINCT uws.business_id) AS n
      FROM user_workspace_selections uws
      JOIN businesses b ON b.id = uws.business_id
      JOIN my_industry mi ON COALESCE(b.industry, 'unspecified') = mi.ind
    ),
    my_selected AS (
      SELECT unnest(COALESCE(uws.selected_tools, '{}'::TEXT[])) AS module_key
      FROM user_workspace_selections uws WHERE uws.business_id = p_business_id
    ),
    sector_agg AS (
      SELECT module_key, COUNT(*) AS sector_count
      FROM sector_selected GROUP BY module_key
    )
    INSERT INTO claims (business_id, claim_type, status, rule_id, severity,
      subject_type, subject_id, statement, evidence, confidence, expected_impact)
    SELECT p_business_id, 'RECOMMENDATION', 'issued', 'SECTOR-001', 'info',
      'module', NULL,
      ROUND((sa.sector_count::NUMERIC / (SELECT n FROM sector_total) * 100)::numeric,0)
        || '% of businesses in your sector ("' || (SELECT ind FROM my_industry)
        || '") use "' || sa.module_key || '", but you haven''t enabled it. Consider
        whether it''s relevant to your operations.',
      jsonb_build_object('module_key', sa.module_key,
        'sector_businesses_selected', sa.sector_count,
        'sector_sample_size', (SELECT n FROM sector_total),
        'sector_adoption_pct', ROUND((sa.sector_count::NUMERIC / (SELECT n FROM sector_total) * 100)::numeric,1)),
      0.5,
      jsonb_build_object('description', 'Catch up to sector norms')
    FROM sector_agg sa
    WHERE (SELECT n FROM sector_total) >= 5  -- §21 small-data guard
      AND sa.sector_count::NUMERIC / (SELECT n FROM sector_total) >= 0.5
      AND NOT EXISTS (SELECT 1 FROM my_selected ms WHERE ms.module_key = sa.module_key)
      AND NOT has_open_recommendation(p_business_id, 'SECTOR-001', NULL)
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    rule_id := 'SECTOR-001'; issued_count := v_n; RETURN NEXT;
  EXCEPTION WHEN OTHERS THEN
    rule_id := 'SECTOR-001'; issued_count := 0; RETURN NEXT;
  END;

  RETURN;
END;

$function$;

COMMENT ON FUNCTION public.run_behavior_recommendation_rules(uuid) IS
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT.';
