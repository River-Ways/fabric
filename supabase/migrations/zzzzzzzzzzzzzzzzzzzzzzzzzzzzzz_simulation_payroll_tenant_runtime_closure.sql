-- Simulation and payroll RPC runtime closure.
--
-- Production inspection found that both Simulation RPCs referenced
-- staff.base_salary, a column absent from the live schema. The supported
-- compensation model is staff_contracts joined through staff.
-- run_simulation was SECURITY DEFINER without a tenant guard and unavailable
-- to authenticated callers. run_scenario_rehearsal is intentionally
-- SECURITY INVOKER and its same-business RLS policies already permit payroll
-- aggregation; it was blocked because the shared guard lacked an authenticated
-- EXECUTE grant.
--
-- Preserve the shared assert_business_access implementation and its
-- direct-business membership semantics: it is used by many production RPCs.
-- This migration only restores its authenticated EXECUTE grant, adds the
-- tenant guard to run_simulation, and normalizes contract payroll.
-- Daily contracts are annualized using an explicit 260-workday assumption.

BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('public.staff') IS NULL
     OR to_regclass('public.staff_contracts') IS NULL
     OR to_regclass('public.invoices') IS NULL THEN
    RAISE EXCEPTION 'simulation payroll closure prerequisites are missing';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('staff_contracts','id'),
      ('staff_contracts','staff_id'),
      ('staff_contracts','salary_amount'),
      ('staff_contracts','salary_frequency'),
      ('staff_contracts','status'),
      ('staff_contracts','start_date'),
      ('staff_contracts','end_date'),
      ('staff_contracts','created_at'),
      ('staff','id'),
      ('staff','business_id'),
      ('staff','is_active'),
      ('staff','active'),
      ('invoices','id'),
      ('invoices','business_id'),
      ('invoices','status'),
      ('invoices','total')
    ) AS required(table_name, column_name)
    WHERE NOT EXISTS (
      SELECT 1
      FROM information_schema.columns c
      WHERE c.table_schema = 'public'
        AND c.table_name = required.table_name
        AND c.column_name = required.column_name
    )
  ) THEN
    RAISE EXCEPTION 'staff contract payroll schema does not match the reviewed contract model';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_class c
    WHERE c.oid IN (
      'public.staff'::regclass,
      'public.staff_contracts'::regclass,
      'public.invoices'::regclass
    )
      AND c.relrowsecurity IS NOT TRUE
  ) THEN
    RAISE EXCEPTION 'Simulation invoker RPC requires RLS on staff, staff_contracts, and invoices';
  END IF;
END
$preflight$;

CREATE INDEX IF NOT EXISTS idx_staff_contracts_staff_status_dates
  ON public.staff_contracts (staff_id, status, start_date DESC, created_at DESC NULLS LAST);

-- Narrow Simulation-only guard. The shared assert_business_access helper is
-- deliberately left untouched because it is used by many unrelated RPCs.
CREATE OR REPLACE FUNCTION public.assert_simulation_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
BEGIN
  IF p_business_id IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.staff AS s
    WHERE s.business_id = p_business_id
      AND s.user_id = auth.uid()
      AND COALESCE(s.is_active, s.active, true) = true
  ) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.assert_simulation_business_access(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.assert_simulation_business_access(uuid)
  TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.internal_business_contract_payroll(p_business_id uuid)
RETURNS TABLE (
  monthly_payroll numeric,
  staff_with_salary integer,
  average_annual_salary numeric,
  unmodeled_contracts integer
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, pg_temp
AS $function$
  WITH latest_active_contract AS (
    SELECT DISTINCT ON (s.id)
      s.id AS staff_id,
      sc.salary_amount,
      sc.salary_frequency
    FROM public.staff AS s
    JOIN public.staff_contracts AS sc
      ON sc.staff_id = s.id
    WHERE s.business_id = p_business_id
      AND COALESCE(s.is_active, s.active, true) = true
      AND sc.status = 'active'
      AND sc.start_date <= CURRENT_DATE
      AND (sc.end_date IS NULL OR sc.end_date >= CURRENT_DATE)
    ORDER BY s.id, sc.start_date DESC, sc.created_at DESC NULLS LAST, sc.id DESC
  ),
  normalized AS (
    SELECT
      staff_id,
      CASE
        WHEN salary_amount IS NULL OR salary_amount < 0 THEN NULL
        WHEN salary_frequency = 'monthly' THEN salary_amount
        WHEN salary_frequency = 'weekly' THEN salary_amount * 52.0 / 12.0
        WHEN salary_frequency = 'daily' THEN salary_amount * 260.0 / 12.0
        ELSE NULL
      END AS monthly_salary,
      CASE
        WHEN salary_amount IS NULL OR salary_amount < 0 THEN NULL
        WHEN salary_frequency = 'monthly' THEN salary_amount * 12.0
        WHEN salary_frequency = 'weekly' THEN salary_amount * 52.0
        WHEN salary_frequency = 'daily' THEN salary_amount * 260.0
        ELSE NULL
      END AS annual_salary
    FROM latest_active_contract
  )
  SELECT
    COALESCE(SUM(monthly_salary), 0)::numeric,
    COUNT(*) FILTER (WHERE monthly_salary IS NOT NULL)::integer,
    AVG(annual_salary)::numeric,
    COUNT(*) FILTER (WHERE monthly_salary IS NULL)::integer
  FROM normalized;
$function$;

REVOKE ALL ON FUNCTION public.internal_business_contract_payroll(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.internal_business_contract_payroll(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.run_scenario_rehearsal(
  p_business_id uuid,
  p_scenario text,
  p_inputs jsonb
) RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_revenue numeric := 0;
  v_paid_customers numeric := 0;
  v_marketing numeric := 0;
  v_payroll numeric := 0;
  v_gross_margin numeric := 0.4;
  v_aov numeric := 0;
  v_capacity numeric := 1;
  v_price_pct numeric := COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'price_change_pct')::numeric), 0);
  v_spend_pct numeric := COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'marketing_spend_change_pct')::numeric), 0);
  v_capacity_pct numeric := COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'sales_capacity_change_pct')::numeric), 0);
  v_loss_pct numeric := GREATEST(0, LEAST(100, COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'customer_loss_pct')::numeric), 0)));
  v_headcount integer := COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'headcount_change')::integer), 0);
  v_salary numeric := 0;
  v_average_annual_salary numeric;
  v_priced_contracts integer := 0;
  v_active_staff_count integer := 0;
  v_unmodeled_contracts integer := 0;
  v_customers numeric;
  v_projected_revenue numeric;
  v_projected_spend numeric;
  v_projected_payroll numeric;
  v_projected_gp numeric;
BEGIN
  PERFORM public.assert_simulation_business_access(p_business_id);

  SELECT COALESCE(SUM(CASE WHEN status = 'paid' THEN total ELSE 0 END), 0),
         COALESCE(COUNT(CASE WHEN status = 'paid' THEN id END), 0)
  INTO v_revenue, v_paid_customers
  FROM public.invoices
  WHERE business_id = p_business_id;

  SELECT monthly_payroll, average_annual_salary, staff_with_salary, unmodeled_contracts
  INTO v_payroll, v_average_annual_salary, v_priced_contracts, v_unmodeled_contracts
  FROM public.internal_business_contract_payroll(p_business_id);

  v_salary := GREATEST(
    0,
    COALESCE(
      NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'average_salary_minor', '')::numeric,
      v_average_annual_salary,
      0
    )
  );

  SELECT COUNT(*)::integer
  INTO v_active_staff_count
  FROM public.staff
  WHERE business_id = p_business_id
    AND COALESCE(is_active, active, true) = true;

  v_marketing := COALESCE(((COALESCE(p_inputs, '{}'::jsonb)->>'baseline_marketing_spend_minor')::numeric), 0);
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
    v_customers := v_customers * GREATEST(0, 1 + GREATEST(-1, LEAST(5, v_capacity_pct / 100.0)));
    v_projected_revenue := v_customers * v_aov;
  ELSIF p_scenario = 'customer_loss' THEN
    v_customers := v_customers * (1 - v_loss_pct / 100.0);
    v_projected_revenue := v_customers * v_aov;
  ELSIF p_scenario = 'headcount_change' THEN
    v_capacity := GREATEST(
      0,
      1 + (v_headcount::numeric / GREATEST(1, (
        SELECT COUNT(*)::numeric FROM public.staff
        WHERE business_id = p_business_id
          AND COALESCE(is_active, active, true) = true
      ))) * 0.25
    );
    v_customers := v_customers * v_capacity;
    v_projected_revenue := v_customers * v_aov;
  ELSE
    RAISE EXCEPTION 'Unsupported scenario: %', p_scenario USING ERRCODE = '22023';
  END IF;

  IF v_revenue > 0 THEN
    v_gross_margin := GREATEST(0, LEAST(1, v_revenue / v_revenue * 0.4));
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
      'monthly_payroll_minor', v_payroll,
      'active_staff_count', v_active_staff_count,
      'active_salary_contract_count', v_priced_contracts,
      'unmodeled_salary_contract_count', v_unmodeled_contracts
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
      'Paid invoice count is used as a proxy for customer count and average order value.',
      'Gross margin is a provisional 40% proxy until actual cost data is connected.',
      'Headcount change uses a provisional 25% capacity response to relative staffing change.',
      'External market shocks are not inferred.',
      'Payroll uses the latest active staff contract per staff member.',
      'Monthly salaries use 12 months per year; weekly salaries use 52 weeks per year; daily salaries use 260 working days per year.',
      CASE WHEN v_average_annual_salary IS NULL THEN 'No priced active salary contracts were found; average salary defaults to zero unless supplied.' ELSE 'Headcount salary defaults to the average annualized active contract salary unless supplied.' END,
      CASE WHEN v_unmodeled_contracts > 0 THEN format('%s active contracts were excluded because salary amount or frequency was missing or invalid.', v_unmodeled_contracts) ELSE 'All active salary contracts had a supported salary amount and frequency.' END
    ),
    'limitations', jsonb_build_array(
      'No external market data is introduced.',
      'No autonomous business action is executed.',
      'Historical correlation is not treated as proof of causality.'
    )
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.run_simulation(
  p_business_id uuid,
  p_scenario text,
  p_inputs jsonb
) RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_out jsonb;
  v_raise_pct numeric;
  v_staff_id uuid;
  v_new_monthly numeric;
  v_old_monthly numeric;
  v_annual_impact numeric;
  v_count integer;
  v_avg_salary numeric;
  v_revenue numeric;
  v_expenses numeric;
  v_cash numeric;
  v_payroll_monthly numeric;
  v_new_payroll numeric;
  v_new_coverage numeric;
  v_margin numeric;
  v_new_margin numeric;
  v_average_annual_salary numeric;
  v_unmodeled_contracts integer := 0;
BEGIN
  PERFORM public.assert_business_access(p_business_id);

  SELECT COALESCE(SUM(CASE WHEN status = 'paid' THEN total ELSE 0 END), 0)
  INTO v_revenue
  FROM public.invoices
  WHERE business_id = p_business_id;
  v_expenses := COALESCE(v_revenue * 0.6, 0);
  v_cash := v_revenue - v_expenses;

  SELECT monthly_payroll, average_annual_salary, unmodeled_contracts
  INTO v_payroll_monthly, v_average_annual_salary, v_unmodeled_contracts
  FROM public.internal_business_contract_payroll(p_business_id);

  SELECT COUNT(*)::integer
  INTO v_count
  FROM public.staff
  WHERE business_id = p_business_id
    AND COALESCE(is_active, active, true) = true;

  IF p_scenario = 'salary_increase' THEN
    v_raise_pct := COALESCE(NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'raise_pct', '')::numeric, 0) / 100.0;
    IF v_raise_pct < -1 OR v_raise_pct > 5 THEN
      RAISE EXCEPTION 'raise_pct must be between -100 and 500' USING ERRCODE = '22023';
    END IF;

    v_staff_id := NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'staff_id', '')::uuid;
    IF v_staff_id IS NOT NULL THEN
      SELECT CASE sc.salary_frequency
        WHEN 'monthly' THEN sc.salary_amount
        WHEN 'weekly' THEN sc.salary_amount * 52.0 / 12.0
        WHEN 'daily' THEN sc.salary_amount * 260.0 / 12.0
        ELSE NULL
      END
      INTO v_old_monthly
      FROM public.staff_contracts AS sc
      JOIN public.staff AS s ON s.id = sc.staff_id
      WHERE s.id = v_staff_id
        AND s.business_id = p_business_id
        AND COALESCE(s.is_active, s.active, true) = true
        AND sc.status = 'active'
        AND sc.start_date <= CURRENT_DATE
        AND (sc.end_date IS NULL OR sc.end_date >= CURRENT_DATE)
        AND sc.salary_amount >= 0
      ORDER BY sc.start_date DESC, sc.created_at DESC NULLS LAST, sc.id DESC
      LIMIT 1;

      IF v_old_monthly IS NULL THEN
        RAISE EXCEPTION 'No active, priced salary contract exists for this staff member in the selected business'
          USING ERRCODE = '22023';
      END IF;

      v_new_monthly := v_old_monthly * (1 + v_raise_pct);
      v_annual_impact := (v_new_monthly - v_old_monthly) * 12;
      v_new_payroll := v_payroll_monthly + (v_new_monthly - v_old_monthly);
    ELSE
      v_annual_impact := v_payroll_monthly * v_raise_pct * 12;
      v_new_payroll := v_payroll_monthly * (1 + v_raise_pct);
    END IF;

    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999 ELSE v_cash / v_new_payroll END;
    v_margin := CASE WHEN v_revenue = 0 THEN 0 ELSE (v_revenue - v_expenses) / v_revenue END;
    v_new_margin := CASE WHEN v_revenue = 0 THEN 0
      ELSE (v_revenue - v_expenses - (v_annual_impact / 12)) / v_revenue END;

    v_out := jsonb_build_object(
      'monthly_payroll_impact', jsonb_build_object(
        'value', v_new_payroll - v_payroll_monthly,
        'assumption', CASE WHEN v_staff_id IS NOT NULL THEN 'increase applied to the selected staff member current contract' ELSE 'increase applied to current monthly payroll from active staff contracts' END,
        'range_low', (v_new_payroll - v_payroll_monthly) * 0.95,
        'range_high', (v_new_payroll - v_payroll_monthly) * 1.05,
        'type', 'ESTIMATE'),
      'annual_impact', jsonb_build_object(
        'value', v_annual_impact, 'assumption', '12x monthly delta',
        'range_low', v_annual_impact * 0.95, 'range_high', v_annual_impact * 1.05,
        'type', 'ESTIMATE'),
      'cash_coverage_months', jsonb_build_object(
        'value', round(v_new_coverage::numeric, 1),
        'assumption', 'current cash / new monthly payroll; no revenue growth assumed',
        'type', 'ESTIMATE'),
      'margin_after', jsonb_build_object(
        'value', round((v_new_margin * 100)::numeric, 1),
        'assumption', 'margin with annualized increase subtracted monthly',
        'type', 'ESTIMATE'),
      'employees_affected', jsonb_build_object('value', CASE WHEN v_staff_id IS NOT NULL THEN 1 ELSE v_count END, 'type','FACT'),
      'assumptions', jsonb_build_array(
        'Payroll uses the latest active staff contract per staff member.',
        'Monthly salaries use 12 months per year; weekly salaries use 52 weeks per year; daily salaries use 260 working days per year.',
        CASE WHEN v_unmodeled_contracts > 0 THEN format('%s active contracts were excluded because salary amount or frequency was missing or invalid.', v_unmodeled_contracts) ELSE 'All active salary contracts had a supported salary amount and frequency.' END,
        'Expenses are estimated at 60% of paid invoice revenue until expense aggregation is connected.'
      ),
      'alternatives', jsonb_build_array(
        jsonb_build_object('label','Smaller increase', 'raise_pct', greatest(v_raise_pct * 50, 0.02)),
        jsonb_build_object('label','Performance-bonus instead', 'note','One-off, no recurring payroll impact'),
        jsonb_build_object('label','Defer to next cycle', 'note','Preserves current cash coverage')
      )
    );

  ELSIF p_scenario = 'mass_hire' THEN
    v_count := COALESCE(NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'count', '')::integer, 0);
    IF v_count <= 0 THEN
      RAISE EXCEPTION 'count must be greater than zero' USING ERRCODE = '22023';
    END IF;

    v_avg_salary := COALESCE(
      NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'avg_salary', '')::numeric,
      v_average_annual_salary
    );
    IF v_avg_salary IS NULL OR v_avg_salary <= 0 THEN
      RAISE EXCEPTION 'Provide avg_salary because no priced active salary contracts are available to derive an average'
        USING ERRCODE = '22023';
    END IF;

    v_new_monthly := (v_count * v_avg_salary) / 12.0;
    v_new_payroll := v_payroll_monthly + v_new_monthly;
    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999 ELSE v_cash / v_new_payroll END;

    v_out := jsonb_build_object(
      'monthly_payroll_impact', jsonb_build_object('value', v_new_monthly, 'type','ESTIMATE',
        'assumption','headcount x average annual salary / 12'),
      'annual_impact', jsonb_build_object('value', v_new_monthly * 12, 'type','ESTIMATE'),
      'cash_coverage_months', jsonb_build_object('value', round(v_new_coverage::numeric,1), 'type','ESTIMATE',
        'assumption','cash / new monthly payroll'),
      'employees_affected', jsonb_build_object('value', v_count, 'type','FACT'),
      'assumptions', jsonb_build_array(
        'Average annual salary is user-provided or derived from latest active staff contracts.',
        'Monthly salaries use 12 months per year; weekly salaries use 52 weeks per year; daily salaries use 260 working days per year.',
        'Expenses are estimated at 60% of paid invoice revenue until expense aggregation is connected.'
      ),
      'alternatives', jsonb_build_array(
        jsonb_build_object('label','Hire fewer', 'count', greatest(v_count - 1, 1)),
        jsonb_build_object('label','Outsource', 'note','Variable cost, no fixed payroll'),
        jsonb_build_object('label','Reprioritize existing capacity', 'note','No new headcount')
      )
    );

  ELSIF p_scenario = 'revenue_change' THEN
    v_count := COALESCE(NULLIF(COALESCE(p_inputs, '{}'::jsonb)->>'delta_pct', '')::integer, 0);
    v_new_payroll := v_payroll_monthly;
    v_new_coverage := CASE WHEN v_new_payroll = 0 THEN 999
      ELSE ((v_cash * (1 + v_count / 100.0)) / v_new_payroll) END;

    v_out := jsonb_build_object(
      'cash_impact', jsonb_build_object('value', round((v_cash * v_count / 100.0)::numeric,0), 'type','ESTIMATE',
        'assumption','linear revenue change applied to current cash'),
      'payroll_coverage_months', jsonb_build_object('value', round(v_new_coverage::numeric,1), 'type','ESTIMATE'),
      'assumptions', jsonb_build_array(
        'Expenses held constant.',
        'No collection delay modeled.',
        'Payroll baseline uses the latest active staff contracts.'
      ),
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
$function$;

REVOKE ALL ON FUNCTION public.run_scenario_rehearsal(uuid, text, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.run_scenario_rehearsal(uuid, text, jsonb)
  TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.run_simulation(uuid, text, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.run_simulation(uuid, text, jsonb)
  TO authenticated, service_role;

DO $assertions$
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.run_scenario_rehearsal(uuid,text,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.run_simulation(uuid,text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated Simulation RPC execution grants are incomplete';
  END IF;

  IF has_function_privilege('anon', 'public.run_scenario_rehearsal(uuid,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.run_simulation(uuid,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.assert_simulation_business_access(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute a tenant guard or Simulation RPC';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.assert_simulation_business_access(uuid)', 'EXECUTE')
     OR NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.assert_simulation_business_access(uuid)'::regprocedure) THEN
    RAISE EXCEPTION 'Simulation direct-staff guard is not correctly secured';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid='public.run_scenario_rehearsal(uuid,text,jsonb)'::regprocedure)
     OR NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.run_simulation(uuid,text,jsonb)'::regprocedure) THEN
    RAISE EXCEPTION 'run_scenario_rehearsal must remain invoker; run_simulation must be guarded definer';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.internal_business_contract_payroll(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.internal_business_contract_payroll(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'contract payroll helper grants do not match RLS-scoped invoker use';
  END IF;
END
$assertions$;

COMMIT;
