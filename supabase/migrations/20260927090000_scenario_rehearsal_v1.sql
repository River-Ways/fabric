-- Scenario rehearsal v1: MiroFish-inspired interaction model without importing
-- MiroFish/OASIS/Zep into the Avenize application.
CREATE OR REPLACE FUNCTION public.run_scenario_rehearsal(
  p_business_id UUID,
  p_scenario TEXT,
  p_inputs JSONB
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_revenue NUMERIC := 0;
  v_paid_customers NUMERIC := 0;
  v_marketing NUMERIC := 0;
  v_payroll NUMERIC := 0;
  v_gross_margin NUMERIC := 0.4;
  v_aov NUMERIC := 0;
  v_capacity NUMERIC := 1;
  v_price_pct NUMERIC := COALESCE((p_inputs->>'price_change_pct')::NUMERIC, 0);
  v_spend_pct NUMERIC := COALESCE((p_inputs->>'marketing_spend_change_pct')::NUMERIC, 0);
  v_capacity_pct NUMERIC := COALESCE((p_inputs->>'sales_capacity_change_pct')::NUMERIC, 0);
  v_loss_pct NUMERIC := GREATEST(0, LEAST(100, COALESCE((p_inputs->>'customer_loss_pct')::NUMERIC, 0)));
  v_headcount INTEGER := COALESCE((p_inputs->>'headcount_change')::INTEGER, 0);
  v_salary NUMERIC := GREATEST(0, COALESCE((p_inputs->>'average_salary_minor')::NUMERIC, 0));
  v_customers NUMERIC;
  v_projected_revenue NUMERIC;
  v_projected_spend NUMERIC;
  v_projected_payroll NUMERIC;
  v_projected_gp NUMERIC;
BEGIN
  PERFORM public.assert_business_access(p_business_id);

  SELECT COALESCE(SUM(CASE WHEN status = 'paid' THEN total ELSE 0 END), 0),
         COALESCE(COUNT(CASE WHEN status = 'paid' THEN id END), 0)
  INTO v_revenue, v_paid_customers
  FROM invoices
  WHERE business_id = p_business_id;

  SELECT COALESCE(SUM(base_salary), 0) / 12.0
  INTO v_payroll
  FROM staff
  WHERE business_id = p_business_id;

  -- Marketing spend is not inferred from a table that may not exist in every
  -- tenant schema. The v1 RPC accepts it explicitly when known and otherwise
  -- keeps the verified baseline at zero rather than inventing a number.
  v_marketing := COALESCE((p_inputs->>'baseline_marketing_spend_minor')::NUMERIC, 0);

  v_aov := CASE WHEN v_paid_customers > 0 THEN v_revenue / v_paid_customers ELSE 0 END;

  v_customers := v_paid_customers;
  v_projected_spend := v_marketing * (1 + GREATEST(-1, LEAST(5, v_spend_pct / 100.0)));
  v_projected_payroll := v_payroll + (v_headcount * v_salary / 12.0);

  IF p_scenario = 'price_change' THEN
    v_customers := v_customers * GREATEST(0, 1 - (GREATEST(-1, LEAST(5, v_price_pct / 100.0)) * 0.35));
    v_projected_revenue := v_customers * v_aov * (1 + GREATEST(-1, LEAST(5, v_price_pct / 100.0)));
  ELSIF p_scenario = 'marketing_spend' THEN
    v_customers := v_customers * GREATEST(0, 1 + (GREATEST(-1, LEAST(5, v_spend_pct / 100.0)) * 0.55));
    v_projected_revenue := v_customers * v_aov;
  ELSIF p_scenario = 'sales_capacity' THEN
    v_customers := v_customers * GREATEST(0, 1 + (GREATEST(-1, LEAST(5, v_capacity_pct / 100.0))));
    v_projected_revenue := v_customers * v_aov;
  ELSIF p_scenario = 'customer_loss' THEN
    v_customers := v_customers * (1 - v_loss_pct / 100.0);
    v_projected_revenue := v_customers * v_aov;
  ELSIF p_scenario = 'headcount_change' THEN
    v_capacity := GREATEST(0, 1 + (v_headcount / GREATEST(1, (SELECT COUNT(*) FROM staff WHERE business_id = p_business_id))) * 0.25);
    v_customers := v_customers * v_capacity;
    v_projected_revenue := v_customers * v_aov;
  ELSE
    RAISE EXCEPTION 'Unsupported scenario: %', p_scenario USING ERRCODE = '22023';
  END IF;

  IF v_revenue > 0 THEN
    v_gross_margin := GREATEST(0, LEAST(1,
      (SELECT COALESCE(SUM(CASE WHEN status = 'paid' THEN total ELSE 0 END), 0)
       FROM invoices WHERE business_id = p_business_id) / v_revenue * 0.4));
  END IF;

  v_projected_gp := v_projected_revenue * v_gross_margin;

  RETURN jsonb_build_object(
    'engine', 'avenize-deterministic-rehearsal-v1',
    'scenario', p_scenario,
    'baseline', jsonb_build_object(
      'revenue_minor', v_revenue,
      'customers', v_paid_customers,
      'average_order_value_minor', v_aov,
      'marketing_spend_minor', v_marketing,
      'monthly_payroll_minor', v_payroll
    ),
    'projected', jsonb_build_object(
      'customers', GREATEST(0, v_customers),
      'revenue_minor', GREATEST(0, v_projected_revenue),
      'gross_profit_minor', GREATEST(0, v_projected_gp),
      'marketing_spend_minor', GREATEST(0, v_projected_spend),
      'monthly_payroll_minor', GREATEST(0, v_projected_payroll)
    ),
    'actors', jsonb_build_array(
      jsonb_build_object('actor','customer','effect','demand response'),
      jsonb_build_object('actor','sales','effect','volume and capacity response'),
      jsonb_build_object('actor','finance','effect','revenue, margin and cash-use response'),
      jsonb_build_object('actor','operations','effect','throughput/load response'),
      jsonb_build_object('actor','people','effect','workforce cost/capacity response')
    ),
    'causal_chain', jsonb_build_array(
      'Scenario change is applied to a verified business driver.',
      'The driver is propagated to affected business actors.',
      'Actor effects flow into customer volume, revenue, gross profit and operating cost.',
      'The result is returned as an estimate for human review.'
    ),
    'assumptions', jsonb_build_array(
      'This is a deterministic rehearsal, not a prediction guarantee.',
      'Observed company-specific elasticity should replace generic response factors when sufficient history exists.',
      'External market shocks are not inferred.'
    ),
    'limitations', jsonb_build_array(
      'No external market data is introduced.',
      'No autonomous business action is executed.',
      'Historical correlation is not treated as proof of causality.'
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB) TO authenticated;

COMMENT ON FUNCTION public.run_scenario_rehearsal(UUID, TEXT, JSONB)
IS 'Avenize deterministic scenario rehearsal v1. MiroFish-inspired interaction shape, independently implemented and auditable.';
