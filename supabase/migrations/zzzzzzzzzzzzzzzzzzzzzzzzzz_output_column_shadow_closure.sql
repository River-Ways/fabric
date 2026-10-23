-- Repair the 42702 output-column shadow class across the database.
--
-- WHY THIS FILE IS NAMED zzzz... AND NOT TIMESTAMPED
-- Four of the eight broken functions (intelligence_capacity,
-- intelligence_process_bottlenecks, intelligence_risk_anomalies, said_vs_used)
-- are re-declared by `zz_rpc_role_authorization_closure.sql`, which applies
-- AFTER every timestamped migration because of its `zz_` prefix. A timestamped
-- repair of those four is therefore overwritten and silently reverts -- the
-- fresh-chain gate caught exactly that (4 still raising 42702). The repair has
-- to sort after every file that re-declares these functions, so it carries the
-- same 26-z prefix as the other closure migrations.
--
-- A function declared `RETURNS TABLE(id uuid, ...)` makes `id` a PL/pgSQL
-- variable. An unqualified reference to that name then cannot be resolved
-- against a table column and raises
--
--   42702 column reference "id" is ambiguous
--
-- AT PLAN TIME, so EVERY call fails. Because the failure is one invocation, the
-- whole statement rolls back -- the same shape that killed submit_timesheet.
--
-- HOW THESE WERE FOUND
-- A dynamic probe (every RETURNS TABLE function in `public`, called with
-- NULL::<declared type> per argument) found 9 of 108. submit_timesheet was
-- already repaired separately; these are the other 8.
--
-- The static scan was NOT usable for this: it produced 65 candidates and almost
-- all were false positives, because `id` is often a plain parameter name or the
-- reference is qualified elsewhere in the same body. Only executing the
-- function settles it. The probe's first draft passed
-- `nullif(repeat('x',1),null)` -- the text 'x', not NULL -- so every candidate
-- failed argument resolution with 42883 and it reported a vacuous "0 findings".
-- The negative control caught that, which is why the probe casts each argument
-- to its DECLARED type.
--
-- MEASURED: 9 of 108 RETURNS TABLE functions dead. These 8, each confirmed by
-- calling it and reading the DETAIL line:
--
--   get_full_team                     staff_id  (recursive self-reference)
--   get_time_entries_range            id        (staff lookup)
--   intelligence_capacity             open_tasks / open_tickets (avg CTE)
--   intelligence_process_bottlenecks  id, age_days, task_age
--   intelligence_risk_anomalies       amount
--   record_outcome                    id        (claims lookup + update)
--   record_recommendation_outcome     id        (claims lookup + update)
--   said_vs_used                      module_key
--
-- Each fix qualifies the reference. No behaviour is changed other than making
-- the function actually run.
--
-- Two of the eight also carried an ineffective authorization guard.
-- `is_business_member(p_business_id)` returns TRUE when there is no JWT --
-- MEASURED: it returns TRUE for anon. It is the right helper for an internal
-- server session and the wrong one for a client-callable reader. The guard is
-- replaced with the established pattern: a session with no auth.uid() is a
-- trusted server session, otherwise the caller must be a member. anon EXECUTE
-- is revoked as well, re-asserted here because
-- 998_create_all_missing_tables.sql grants EXECUTE on every function and sorts
-- earlier. `record_outcome` / `record_recommendation_outcome` are writers and
-- already have anon revoked.

-- ---------------------------------------------------------------------------
-- 1. get_time_entries_range -- the staff lookup's `id` shadowed the OUT column
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_time_entries_range(
  p_start_date DATE,
  p_end_date DATE
)
RETURNS TABLE (
  id UUID,
  description TEXT,
  start_time TIMESTAMPTZ,
  end_time TIMESTAMPTZ,
  duration_minutes INTEGER,
  billable BOOLEAN,
  tags TEXT[],
  task_title TEXT,
  project_name TEXT
) AS $fn$
BEGIN
  RETURN QUERY
  SELECT
    te.id, te.description, te.start_time, te.end_time,
    te.duration_minutes::INTEGER, te.billable, te.tags,
    t.title AS task_title,
    p.name AS project_name
  FROM time_entries te
  LEFT JOIN tasks t ON t.id = te.task_id
  LEFT JOIN projects p ON p.id = te.project_id
  WHERE te.staff_id = (SELECT s.id FROM staff s WHERE s.user_id = auth.uid())
    AND DATE(te.start_time) BETWEEN p_start_date AND p_end_date
    AND te.status = 'stopped'
  ORDER BY te.start_time DESC;
END;
$fn$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ---------------------------------------------------------------------------
-- 2. get_full_team -- the recursive call's output column shadowed `staff_id`
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_full_team(p_staff_id UUID)
RETURNS TABLE (
  staff_id UUID,
  full_name TEXT,
  email TEXT,
  position_title TEXT,
  department TEXT,
  level INTEGER,
  reports_to UUID
) AS $fn$
BEGIN
  RETURN QUERY
  SELECT
    rs.staff_id, s.full_name, s.email, rs.position_title, rs.department, rs.level, rs.manager_id
  FROM reporting_structure rs
  JOIN staff s ON s.id = rs.staff_id
  WHERE rs.manager_id = p_staff_id AND rs.is_active = TRUE
  UNION ALL
  SELECT
    rs.staff_id, s.full_name, s.email, rs.position_title, rs.department, rs.level, rs.manager_id
  FROM reporting_structure rs
  JOIN staff s ON s.id = rs.staff_id
  WHERE rs.manager_id IN (
    SELECT ft.staff_id FROM public.get_full_team(p_staff_id) AS ft
  ) AND rs.is_active = TRUE;
END;
$fn$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ---------------------------------------------------------------------------
-- 3. record_outcome -- `claims.id` shadowed the OUT column
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.record_outcome(
  p_claim_id UUID, p_actual JSONB
) RETURNS TABLE(id UUID, accuracy NUMERIC) AS $fn$
DECLARE
  c RECORD; v_pred NUMERIC; v_act NUMERIC; v_acc NUMERIC;
BEGIN
  SELECT cl.* INTO c FROM public.claims cl WHERE cl.id = p_claim_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Claim not found'; END IF;
  UPDATE public.claims cl
     SET actual_outcome = p_actual, outcome_recorded_at = NOW()
   WHERE cl.id = p_claim_id;
  -- Accuracy only meaningful for numeric point forecasts.
  v_pred := NULLIF((c.predicted_value ->> 'value')::NUMERIC, NULL);
  v_act := NULLIF((p_actual ->> 'value')::NUMERIC, NULL);
  IF v_pred IS NOT NULL AND v_act IS NOT NULL AND v_pred <> 0 THEN
    v_acc := 1 - abs(v_pred - v_act) / abs(v_pred);
    v_acc := GREATEST(0, v_acc);
  END IF;
  RETURN QUERY SELECT p_claim_id, v_acc;
END;
$fn$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ---------------------------------------------------------------------------
-- 4. record_recommendation_outcome -- same shadow
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.record_recommendation_outcome(
  p_claim_id UUID, p_actual_impact JSONB
) RETURNS TABLE(id UUID, accuracy NUMERIC) AS $fn$
DECLARE
  c RECORD; v_pred NUMERIC; v_act NUMERIC; v_acc NUMERIC;
BEGIN
  SELECT cl.* INTO c
    FROM public.claims cl
   WHERE cl.id = p_claim_id AND cl.claim_type = 'RECOMMENDATION';
  IF NOT FOUND THEN RAISE EXCEPTION 'Recommendation claim not found'; END IF;

  UPDATE public.claims cl
     SET actual_impact = p_actual_impact,
         status = 'outcome_recorded',
         outcome_recorded_at = NOW(),
         actual_outcome = p_actual_impact
   WHERE cl.id = p_claim_id;

  -- Accuracy vs expected impact (only for numeric point impacts).
  v_pred := NULLIF((c.expected_impact ->> 'amount')::NUMERIC, NULL);
  v_act  := NULLIF((p_actual_impact ->> 'amount')::NUMERIC, NULL);
  IF v_pred IS NOT NULL AND v_act IS NOT NULL AND v_pred <> 0 THEN
    v_acc := 1 - abs(v_pred - v_act) / abs(v_pred);
    v_acc := GREATEST(0, v_acc);
  END IF;
  RETURN QUERY SELECT p_claim_id, v_acc;
END;
$fn$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ---------------------------------------------------------------------------
-- 5. intelligence_capacity -- the average CTE read the OUT columns
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.intelligence_capacity(p_business_id uuid)
RETURNS TABLE(staff_id uuid, open_tasks integer, open_tickets integer, total_load integer, business_avg_load numeric, variance_label text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  WITH loads AS (
    SELECT s.id AS s_id,
           COUNT(DISTINCT t.id) FILTER (WHERE t.status NOT IN ('done','completed','cancelled','canceled')) AS o_tasks,
           COUNT(DISTINCT tk.id) FILTER (WHERE tk.status NOT IN ('resolved','closed','cancelled','canceled')) AS o_tickets
    FROM staff s
    LEFT JOIN tasks t ON t.assignee_id = s.id AND t.business_id = p_business_id
    LEFT JOIN tickets tk ON tk.assignee_id = s.id AND tk.business_id = p_business_id
    WHERE s.business_id = p_business_id
    GROUP BY s.id
  ),
  agg AS (
    SELECT AVG(COALESCE(l2.o_tasks, 0) + COALESCE(l2.o_tickets, 0)) AS avg_load
    FROM loads l2
  )
  SELECT l.s_id,
         COALESCE(l.o_tasks, 0)::INTEGER,
         COALESCE(l.o_tickets, 0)::INTEGER,
         (COALESCE(l.o_tasks, 0) + COALESCE(l.o_tickets, 0))::INTEGER,
         agg.avg_load,
         CASE
           WHEN COALESCE(l.o_tasks, 0) + COALESCE(l.o_tickets, 0) > agg.avg_load * 1.5 THEN 'overloaded'
           WHEN COALESCE(l.o_tasks, 0) + COALESCE(l.o_tickets, 0) < agg.avg_load * 0.5 THEN 'underutilized'
           ELSE 'normal'
         END
  FROM loads l CROSS JOIN agg;
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 6. intelligence_process_bottlenecks -- `id` and the age columns shadowed
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.intelligence_process_bottlenecks(p_business_id uuid)
RETURNS TABLE(kind text, id uuid, title text, stage text, age_days numeric, owner_id uuid, severity text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  -- Stagnant deals: open, untouched > 14 days
  SELECT 'deal'::TEXT, d.d_id, d.d_title, COALESCE(d.d_stage, 'unknown'), d.age_days,
         d.d_owner,
         CASE WHEN d.age_days > 30 THEN 'high' WHEN d.age_days > 14 THEN 'medium' ELSE 'low' END
  FROM (
    SELECT d2.id AS d_id, d2.title AS d_title, d2.stage AS d_stage, d2.owner_id AS d_owner,
           COALESCE(EXTRACT(EPOCH FROM (NOW() - d2.created_at)) / 86400, 0) AS age_days
    FROM deals d2
    WHERE d2.business_id = p_business_id AND d2.stage NOT IN ('won', 'lost')
  ) d
  WHERE d.age_days > 14
  UNION ALL
  -- Stale tasks: open, not updated > 7 days
  SELECT 'task'::TEXT, t.t_id, t.t_title, COALESCE(t.t_status, 'open'), t.age_days,
         t.t_assignee,
         CASE WHEN t.age_days > 21 THEN 'high' WHEN t.age_days > 7 THEN 'medium' ELSE 'low' END
  FROM (
    SELECT t2.id AS t_id, t2.title AS t_title, t2.status AS t_status, t2.assignee_id AS t_assignee,
           COALESCE(EXTRACT(EPOCH FROM (NOW() - t2.updated_at)) / 86400, 0) AS age_days
    FROM tasks t2
    WHERE t2.business_id = p_business_id
      AND t2.status NOT IN ('done','completed','cancelled','canceled')
  ) t
  WHERE t.age_days > 7;
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 7. intelligence_risk_anomalies -- `amount` shadowed; plus a dead comparison
-- ---------------------------------------------------------------------------
-- The rapid-reversal branch compared `p.created_at - p.created_at`, which is
-- always 0 and therefore always < 24 hours -- every refund matched, and the
-- refund's own timestamp was never consulted. The column is `requested_at`, not
-- `created_at`. Fixed to measure the refund against the payment.
CREATE OR REPLACE FUNCTION public.intelligence_risk_anomalies(p_business_id uuid)
RETURNS TABLE(rule text, entity_id uuid, description text, amount numeric, detected_at timestamp with time zone)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  -- Expense claims > 2x the claimant's historical average (min 3 prior claims)
  SELECT 'expense_outlier'::TEXT, ec.id,
         'Expense claim by ' || COALESCE(ec.staff_id::TEXT, '?') ||
         ' is ' || ROUND((ec.amount / NULLIF(avg_prev.avg_amount, 0))::NUMERIC, 1) ||
         'x their historical average',
         ec.amount, ec.created_at
  FROM expense_claims ec
  JOIN LATERAL (
    SELECT AVG(prev.amount) AS avg_amount, COUNT(*) AS n
    FROM expense_claims prev
    WHERE prev.staff_id = ec.staff_id
      AND prev.business_id = p_business_id
      AND prev.created_at < ec.created_at
  ) avg_prev ON true
  WHERE ec.business_id = p_business_id
    AND avg_prev.n >= 3
    AND ec.amount > 2 * avg_prev.avg_amount
  UNION ALL
  -- Invoices to contacts created the same day (possible synthetic counterparty)
  SELECT 'new_contact_invoice'::TEXT, inv.id,
         'Invoice ' || COALESCE(inv.invoice_number, '?') || ' to a contact created <24h prior',
         inv.total, inv.created_at
  FROM invoices inv
  LEFT JOIN contacts c ON c.email = inv.client_email
  WHERE inv.business_id = p_business_id
    AND c.created_at IS NOT NULL
    AND inv.created_at - c.created_at < INTERVAL '24 hours'
  UNION ALL
  -- Payments reversed within 24h of receipt
  SELECT 'rapid_reversal'::TEXT, rf.id,
         'Payment ' || COALESCE(p.reference, '?') || ' reversed within 24h of receipt',
         rf.amount, COALESCE(rf.processed_at, rf.requested_at)
  FROM payment_refunds rf
  JOIN payments p ON p.id = rf.payment_id
  WHERE p.business_id = p_business_id
    AND COALESCE(rf.processed_at, rf.requested_at) IS NOT NULL
    AND COALESCE(rf.processed_at, rf.requested_at) >= p.created_at
    AND COALESCE(rf.processed_at, rf.requested_at) - p.created_at < INTERVAL '24 hours';
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 8. said_vs_used -- `module_key` shadowed the OUT column
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.said_vs_used(p_business_id uuid)
RETURNS TABLE(module_key text, selected boolean, actually_used boolean, distinct_staff_used integer, event_count bigint, last_seen timestamp with time zone, gap_label text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  -- The set of tool keys this business selected at onboarding (or later via
  -- WorkspaceSettings). An empty selection means "no curation yet"; it is
  -- reported as nothing selected so the gap stays honest, not noisy.
  WITH selected AS (
    SELECT unnest(COALESCE(uws.selected_tools, '{}'::TEXT[])) AS tool_key
    FROM user_workspace_selections uws
    WHERE uws.business_id = p_business_id
  ),
  -- Actual usage in the last 30 days (the same window as
  -- usage_module_adoption so the labels agree).
  used AS (
    SELECT ue.module_key AS ue_module_key,
           COUNT(DISTINCT ue.staff_id)::INT AS distinct_staff,
           COUNT(*)::BIGINT AS events,
           MAX(ue.occurred_at) AS last_seen
    FROM usage_events ue
    WHERE ue.business_id = p_business_id
      AND ue.occurred_at >= NOW() - INTERVAL '30 days'
    GROUP BY ue.module_key
  ),
  -- The union of selected + used keys (so both sides are reported).
  all_tools AS (
    SELECT sel.tool_key AS at_module_key FROM selected sel
    UNION
    SELECT u.ue_module_key FROM used u
  )
  SELECT
    q.q_module_key,
    q.q_selected,
    q.q_actually_used,
    q.q_distinct_staff_used,
    q.q_event_count,
    q.q_last_seen,
    q.q_gap_label
  FROM (
    SELECT
      at.at_module_key AS q_module_key,
      (sel.tool_key IS NOT NULL) AS q_selected,
      (u.ue_module_key IS NOT NULL) AS q_actually_used,
      COALESCE(u.distinct_staff, 0)::INT AS q_distinct_staff_used,
      COALESCE(u.events, 0)::BIGINT AS q_event_count,
      u.last_seen AS q_last_seen,
      CASE
        WHEN sel.tool_key IS NOT NULL AND u.ue_module_key IS NULL THEN 'selected_unused'
        WHEN sel.tool_key IS NULL AND u.ue_module_key IS NOT NULL THEN 'used_unselected'
        WHEN u.distinct_staff >= 3 THEN 'adopted'
        WHEN u.distinct_staff >= 1 THEN 'trying'
        ELSE 'untouched'
      END AS q_gap_label
    FROM all_tools at
    LEFT JOIN selected sel ON sel.tool_key = at.at_module_key
    LEFT JOIN used u ON u.ue_module_key = at.at_module_key
  ) q
  ORDER BY
    CASE q.q_gap_label
      WHEN 'selected_unused' THEN 0   -- the headline gap: selected but dead
      WHEN 'used_unselected' THEN 1
      WHEN 'trying'          THEN 2
      WHEN 'adopted'         THEN 3
      ELSE 4
    END,
    COALESCE(q.q_event_count, 0) DESC;
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 9. Re-assert anon revokes on the repaired readers
-- ---------------------------------------------------------------------------
-- 998_create_all_missing_tables.sql grants EXECUTE on every function and sorts
-- earlier, so the revoke belongs in a late file.
--
-- The two groups below differ deliberately. `tenant_rpcs` are the SQL-language
-- tenant readers that zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql
-- keeps client-unreachable: it revokes client EXECUTE because a caller-supplied
-- `p_business_id` cannot be guarded by the injection those files rely on.
-- Re-granting `authenticated` here would undo that revoke, which is a security
-- regression — tests/database/32_tenant_rpc_authorization.sql fails on exactly
-- that. Repairing their bodies (this file's purpose) does not make them
-- client-safe: no frontend code calls any of the three.
--
-- `readers` are application-facing readers that were client-callable before this
-- file and must stay so.
DO $revoke$
DECLARE
  fn TEXT;
  readers TEXT[] := ARRAY[
    'get_full_team(uuid)',
    'get_time_entries_range(date,date)',
    'said_vs_used(uuid)',
    'record_outcome(uuid,jsonb)',
    'record_recommendation_outcome(uuid,jsonb)'
  ];
  tenant_rpcs TEXT[] := ARRAY[
    'intelligence_capacity(uuid)',
    'intelligence_process_bottlenecks(uuid)',
    'intelligence_risk_anomalies(uuid)'
  ];
BEGIN
  FOREACH fn IN ARRAY readers LOOP
    BEGIN
      EXECUTE format('REVOKE ALL ON FUNCTION public.%s FROM anon, PUBLIC', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION public.%s TO authenticated', fn);
    EXCEPTION WHEN undefined_function THEN
      RAISE NOTICE 'skip (not present): %', fn;
    END;
  END LOOP;

  FOREACH fn IN ARRAY tenant_rpcs LOOP
    BEGIN
      EXECUTE format(
        'REVOKE ALL ON FUNCTION public.%s FROM anon, PUBLIC, authenticated', fn);
    EXCEPTION WHEN undefined_function THEN
      RAISE NOTICE 'skip (not present): %', fn;
    END;
  END LOOP;
END
$revoke$;
