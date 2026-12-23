-- ===========================================================================
-- Stop the derived payroll-amount disclosure through attention_exceptions
-- ===========================================================================
-- Issue #1029. `payroll_runs` is management-only, but `scan_exceptions` is
-- SECURITY DEFINER: it reads payroll_runs as the table owner and wrote
-- `total_net` into `attention_exceptions.detail`, a feed every member of the
-- business can SELECT (`attention_viewable` is business-wide, with no role
-- restriction). A plain staff member could therefore read a payroll amount
-- through the feed while a direct payroll_runs read returned zero rows.
--
-- This changes the producer only. It is the narrowest repair that removes the
-- disclosure without choosing an unapproved role policy:
--
--   * `total_net` stays in the WHERE clause as the "is there money in this run"
--     filter, so the signal still fires for the same runs as before.
--   * `total_net` is no longer selected and no longer reaches `detail`, so the
--     feed now carries a status-only summary ("Payroll run draft is not yet
--     paid"). Management keeps the figure on payroll_runs, which is where the
--     role-scoped read belongs.
--
-- Deliberately NOT decided here (issue #1029 leaves these to a human):
--   * whether the feed should carry role-filtered detail per row (a
--     `visibility` column plus a domain+role RLS policy),
--   * whether `observer_snapshot` / `trust_health` should drop `anon` EXECUTE.
-- Those are scope decisions. This migration weakens nothing: it removes data
-- from a surface that was never supposed to carry it.
-- ===========================================================================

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

  -- Unpaid payroll runs. total_net is a filter only (#1029): the amount must
  -- not be copied into a feed every member can read.
  FOR r IN SELECT id, status FROM payroll_runs
    WHERE business_id = p_business_id AND status IN ('draft','calculated') AND total_net > 0
  LOOP
    INSERT INTO attention_exceptions (business_id, domain, severity, title, detail, entity_type, entity_id, suggested_action)
    VALUES (p_business_id, 'people', 'critical',
      'Payroll not paid', CONCAT('Payroll run ', r.status, ' is not yet paid'),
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
  'Scheduled by pg_cron; guard admits service_role because a scheduled run has no JWT. Emits a payroll exception without the amount (#1029).';

-- Rows the previous producer already wrote still carry the figure. Redact them
-- in place: the feed is a derived, self-healing signal (the scanner re-inserts
-- or resolves it), so the amount is not the record of anything. Idempotent --
-- after this runs the pattern no longer matches.
UPDATE attention_exceptions
   SET detail = 'Payroll run is not yet paid'
 WHERE domain = 'people'
   AND entity_type = 'payroll_run'
   AND detail LIKE '% totaling %';
