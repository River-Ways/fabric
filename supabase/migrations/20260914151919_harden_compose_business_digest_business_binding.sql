CREATE OR REPLACE FUNCTION public.compose_business_digest(p_business_id uuid, p_digest_type text DEFAULT 'daily'::text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff RECORD;
  v_owner RECORD;
  v_health JSONB;
  v_recs JSONB;
  v_overdue_count INT;
  v_overdue_total NUMERIC;
  v_low_stock_count INT;
  v_stale_deals INT;
  v_tasks_due INT;
  v_lines JSONB[];
  v_result JSONB;
BEGIN
  SELECT * INTO v_staff FROM get_current_staff();
  IF NOT FOUND THEN RETURN jsonb_build_object('authorized', false); END IF;
  IF v_staff.business_id IS DISTINCT FROM p_business_id THEN RETURN jsonb_build_object('authorized', false); END IF;
  IF v_staff.role NOT IN ('owner', 'admin') THEN RETURN jsonb_build_object('authorized', false); END IF;

  BEGIN
    SELECT * INTO v_health FROM current_business_health WHERE business_id = p_business_id;
  EXCEPTION WHEN OTHERS THEN v_health := NULL; END;
  BEGIN
    SELECT COALESCE(jsonb_agg(r) FILTER (WHERE r->>'status' = 'open'), '[]'::jsonb) INTO v_recs
    FROM (SELECT row_to_json(x) AS r FROM (
      SELECT claim_id, rule_id, statement, severity, expected_impact FROM claims
      WHERE business_id = p_business_id AND status = 'open'
      ORDER BY (CASE severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END), created_at DESC LIMIT 5
    ) x) sub;
  EXCEPTION WHEN OTHERS THEN v_recs := '[]'::jsonb; END;
  BEGIN
    SELECT count(*), COALESCE(sum(balance), 0) INTO v_overdue_count, v_overdue_total FROM invoices
    WHERE business_id = p_business_id AND status NOT IN ('draft', 'cancelled', 'paid') AND balance > 0 AND due_date < CURRENT_DATE;
  EXCEPTION WHEN OTHERS THEN v_overdue_count := 0; v_overdue_total := 0; END;
  BEGIN
    SELECT count(*) INTO v_low_stock_count FROM products
    WHERE business_id = p_business_id AND low_stock_threshold IS NOT NULL AND stock <= low_stock_threshold;
  EXCEPTION WHEN OTHERS THEN v_low_stock_count := 0; END;
  BEGIN
    SELECT count(*) INTO v_stale_deals FROM deals
    WHERE business_id = p_business_id AND stage NOT IN ('won', 'lost') AND updated_at < NOW() - INTERVAL '14 days';
  EXCEPTION WHEN OTHERS THEN v_stale_deals := 0; END;
  BEGIN
    SELECT count(*) INTO v_tasks_due FROM tasks
    WHERE business_id = p_business_id AND status NOT IN ('done', 'cancelled') AND due_date < NOW() + INTERVAL '2 days';
  EXCEPTION WHEN OTHERS THEN v_tasks_due := 0; END;

  v_lines := '{}';
  IF v_health IS NOT NULL AND v_health ? 'overall_score' THEN
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'text', CASE WHEN (v_health->>'overall_score')::int >= 80 THEN 'Your business is healthy — score ' || (v_health->>'overall_score') || '/100.'
        WHEN (v_health->>'overall_score')::int >= 60 THEN 'Your business needs attention — score ' || (v_health->>'overall_score') || '/100.'
        ELSE 'Your business is at risk — score ' || (v_health->>'overall_score') || '/100.' END,
      'source', 'business_health_scores'));
  END IF;
  IF v_overdue_count > 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'text', v_overdue_count || ' overdue invoice' || (CASE WHEN v_overdue_count > 1 THEN 's' ELSE '' END) || ' totalling ' || to_char(v_overdue_total, 'FM999,999,999') || '.',
    'source', 'invoices', 'action', 'Send reminders', 'route', '/app/finance'));
  END IF;
  IF v_low_stock_count > 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'text', v_low_stock_count || ' product' || (CASE WHEN v_low_stock_count > 1 THEN 's are' ELSE ' is' END) || ' running low on stock.',
    'source', 'products', 'action', 'Reorder', 'route', '/app/inventory'));
  END IF;
  IF v_stale_deals > 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'text', v_stale_deals || ' deal' || (CASE WHEN v_stale_deals > 1 THEN 's have' ELSE ' has' END) || ' gone cold (no activity in 14+ days).',
    'source', 'deals', 'action', 'Follow up', 'route', '/app/crm'));
  END IF;
  IF v_tasks_due > 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'text', v_tasks_due || ' task' || (CASE WHEN v_tasks_due > 1 THEN 's need' ELSE ' needs' END) || ' attention in the next 2 days.',
    'source', 'tasks', 'action', 'Review', 'route', '/app/tasks'));
  END IF;
  IF jsonb_array_length(COALESCE(v_recs, '[]'::jsonb)) > 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'text', jsonb_array_length(v_recs) || ' recommendation' || (CASE WHEN jsonb_array_length(v_recs) > 1 THEN 's' ELSE '' END) || ' open on your Executive Cockpit.',
    'source', 'claims', 'action', 'Review', 'route', '/app/cockpit'));
  END IF;
  IF jsonb_array_length(v_lines) = 0 THEN v_lines := v_lines || jsonb_build_array(jsonb_build_object('text', 'Nothing needs your attention right now. All clear.', 'source', 'digest')); END IF;

  SELECT u.email, s.name INTO v_owner FROM staff s JOIN auth.users u ON s.user_id = u.id
  WHERE s.business_id = p_business_id AND s.role = 'owner' LIMIT 1;
  v_result := jsonb_build_object(
    'authorized', true, 'business_id', p_business_id, 'digest_type', p_digest_type,
    'recipient_email', v_owner.email, 'recipient_name', v_owner.name, 'lines', v_lines,
    'stats', jsonb_build_object('overall_score', CASE WHEN v_health ? 'overall_score' THEN (v_health->>'overall_score') ELSE NULL END,
      'overdue_invoices', v_overdue_count, 'overdue_total', v_overdue_total, 'low_stock', v_low_stock_count,
      'stale_deals', v_stale_deals, 'tasks_due', v_tasks_due, 'open_recommendations', jsonb_array_length(COALESCE(v_recs, '[]'::jsonb))),
    'recommendations', v_recs, 'composed_at', NOW());
  RETURN v_result;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'compose_business_digest failed: %', SQLERRM;
  RETURN jsonb_build_object('authorized', false, 'error', 'DIGEST_COMPOSE_FAILED');
END;
$function$;
