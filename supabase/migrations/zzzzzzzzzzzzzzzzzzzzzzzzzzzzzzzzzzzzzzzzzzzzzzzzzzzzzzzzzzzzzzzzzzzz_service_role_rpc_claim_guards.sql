-- Replace SECURITY DEFINER owner checks with explicit caller JWT-role checks.
--
-- current_user inside SECURITY DEFINER is the function owner, not the caller.
-- These service-only RPCs must authorize the request JWT role, while EXECUTE
-- remains revoked from PUBLIC, anon and authenticated.

BEGIN;

CREATE OR REPLACE FUNCTION public.claim_account_deletion_requests(p_limit INTEGER DEFAULT 25)
RETURNS TABLE (request_id UUID, user_id UUID, email TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  WITH eligible AS (
    SELECT r.id
    FROM public.account_deletion_requests r
    JOIN public.staff s ON s.user_id = r.user_id
    JOIN public.businesses b ON b.id = s.business_id
    JOIN public.organization_data_retention_policies p ON p.organization_id = b.organization_id
    WHERE r.status = 'requested' AND p.processing_enabled
      AND r.requested_at + make_interval(days => p.deletion_grace_days) <= now()
      AND NOT EXISTS (
        SELECT 1 FROM public.organization_legal_holds h
        WHERE h.organization_id = b.organization_id AND h.status = 'active'
          AND (h.scope_type = 'organization'
            OR (h.scope_type = 'user' AND h.scope_id = r.user_id)
            OR (h.scope_type = 'business' AND h.scope_id = s.business_id)
            OR (h.scope_type = 'data_domain' AND h.data_domain IN ('account','identity')))
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.staff s2
        WHERE s2.business_id = s.business_id AND s2.role IN ('owner','admin')
          AND s2.user_id <> r.user_id AND COALESCE(s2.active, true) IS TRUE
      )
    ORDER BY r.requested_at
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 25), 100))
    FOR UPDATE OF r SKIP LOCKED
  ), claimed AS (
    UPDATE public.account_deletion_requests r
    SET status='in_review', resolution_note='Claimed by privacy deletion processor after retention and legal-hold checks.'
    FROM eligible e WHERE r.id=e.id
    RETURNING r.id,r.user_id,r.email
  ) SELECT c.id,c.user_id,c.email FROM claimed c;
END; $$;

CREATE OR REPLACE FUNCTION public.finalize_account_deletion(p_request_id UUID,p_success BOOLEAN,p_note TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;
  UPDATE public.account_deletion_requests
  SET status=CASE WHEN p_success THEN 'completed' ELSE 'requested' END,
      processed_at=CASE WHEN p_success THEN now() ELSE NULL END,
      resolution_note=COALESCE(p_note,CASE WHEN p_success THEN 'Personal account authentication record deleted by privacy processor.' ELSE 'Privacy processor could not complete account deletion; request returned to the queue.' END)
  WHERE id=p_request_id AND status='in_review';
END; $$;

CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid,
  p_active boolean DEFAULT true
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, platform, auth, pg_temp
AS $$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, false)
    ON CONFLICT (user_id)
    DO UPDATE SET active = true, updated_at = now();
  ELSE
    UPDATE platform.riverways_admins
       SET active = false,
           updated_at = now()
     WHERE user_id = p_user_id;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_account_deletion_requests(INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_deletion_requests(INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.finalize_account_deletion(UUID,BOOLEAN,TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean) TO service_role;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.claim_account_deletion_requests(integer)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'claim_account_deletion_requests does not authorize the caller JWT role';
  END IF;

  SELECT pg_get_functiondef('public.finalize_account_deletion(uuid,boolean,text)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'finalize_account_deletion does not authorize the caller JWT role';
  END IF;

  SELECT pg_get_functiondef('public.control_plane_set_riverways_admin(uuid,boolean)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('current_user <> ''service_role''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'control_plane_set_riverways_admin does not authorize the caller JWT role';
  END IF;

  IF has_function_privilege('anon', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service-only RPC EXECUTE grants are not correctly restricted';
  END IF;
END;
$verify$;

CREATE OR REPLACE FUNCTION public.refresh_business_metrics(p_business_id UUID)
RETURNS TABLE(metric_key TEXT, status TEXT, sample_size INTEGER)
AS $guard$

DECLARE
  v_claims JSONB;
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
-- SECURITY DEFINER changes current_user to the function owner. Use the
  -- request JWT and original database session to distinguish trusted cron /
  -- service-role execution from a browser caller.
  v_claims := COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb;

  IF NOT (
    v_claims->>'role' = 'service_role'
    OR (
      v_claims = '{}'::jsonb
      AND session_user IN ('postgres', 'supabase_admin', 'service_role')
    )
  ) AND NOT EXISTS (
    SELECT 1
      FROM public.get_current_staff() AS cs
     WHERE cs.business_id = p_business_id
  ) THEN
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

$guard$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.resolve_canonical(p_business_id UUID, p_alias TEXT)
RETURNS TABLE(canonical_type TEXT, canonical_table TEXT)
AS $guard$

BEGIN
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN;
  END IF;
  RETURN QUERY SELECT canonical_type, canonical_table FROM business_ontology
WHERE business_id = p_business_id AND lower(alias) = lower(p_alias)
LIMIT 1;
END;

$guard$ LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO public, extensions, auth, storage, pg_temp;

DO $verify_metrics$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.refresh_business_metrics(uuid)'::regprocedure)
    INTO v_definition;
  IF position('request.jwt.claims' IN v_definition) = 0
     OR position('session_user IN' IN v_definition) = 0
     OR position('get_current_staff()' IN v_definition) = 0
     OR position('pg_temp' IN v_definition) = 0
     OR position('VOLATILE' IN v_definition) = 0
     OR position('current_user <> ''postgres''' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'refresh_business_metrics lacks role-aware tenant guard or secure search_path';
  END IF;

  IF has_function_privilege('anon', 'public.refresh_all_business_metrics()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.refresh_all_business_metrics()', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.refresh_all_business_metrics()', 'EXECUTE') THEN
    RAISE EXCEPTION 'refresh_all_business_metrics is not restricted to service_role';
  END IF;
END;
$verify_metrics$;

COMMIT;
