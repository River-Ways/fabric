-- Red-team closure: resource-ownership (BOLA/IDOR) guards on SECURITY DEFINER
-- RPCs that took a bare resource id with no ownership check, plus the
-- anon-session hole in the canonical membership helper.
--
-- Reproduced cross-tenant on a fresh postgres:15 replay with two synthetic
-- tenants: an authenticated owner of tenant A could read tenant B's account
-- balance, org chart (names + emails) and OKR progress, and could MUTATE
-- tenant B's recommendation lifecycle and HR leave balances. An anonymous
-- (no-JWT) caller could read tenant B's account balance and OKR progress,
-- because is_business_member() treated "no JWT subject" as a trusted server
-- session.
--
-- Fix pattern (matches 20260902100050_harden_remaining_cross_tenant_rpcs.sql):
-- authorization stays INSIDE the function (SECURITY DEFINER bypasses RLS);
-- anonymous sessions are denied at the membership helper; the owning business
-- is derived from the target row and membership asserted; user-scoped RPCs
-- bind to auth.uid(); EXECUTE is revoked from anon.
-- Idempotent: CREATE OR REPLACE + guarded REVOKE.

CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
  SELECT CASE
    WHEN p_business_id IS NULL THEN false
    ELSE
      (
        (
          COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub'
        ) IS NULL
        AND COALESCE(
              COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role',
              ''
            ) NOT IN ('anon','authenticated')
      )
      OR EXISTS (
        SELECT 1 FROM public.get_current_accessible_businesses() ab
        WHERE ab.business_id = p_business_id
      )
  END;
$fn$;

CREATE OR REPLACE FUNCTION public.assert_staff_in_business(p_staff_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.id = p_staff_id;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  RETURN v_biz;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.get_account_balance(p_account_id uuid)
RETURNS TABLE(balance numeric, debit_total numeric, credit_total numeric)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT a.business_id INTO v_biz FROM public.accounts a WHERE a.id = p_account_id;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  RETURN QUERY
  SELECT COALESCE(SUM(jl.debit), 0) - COALESCE(SUM(jl.credit), 0),
         COALESCE(SUM(jl.debit), 0),
         COALESCE(SUM(jl.credit), 0)
  FROM public.journal_lines jl
  WHERE jl.account_id = p_account_id AND jl.business_id = v_biz;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.get_direct_reports(p_staff_id uuid)
RETURNS TABLE(staff_id uuid, full_name text, email text, position_title text, department text, level integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  v_biz := public.assert_staff_in_business(p_staff_id);
  RETURN QUERY
  SELECT rs.staff_id, s.full_name, s.email, rs.position_title, rs.department, rs.level
  FROM public.reporting_structure rs
  JOIN public.staff s ON s.id = rs.staff_id
  WHERE rs.manager_id = p_staff_id AND rs.is_active = TRUE AND rs.business_id = v_biz
  ORDER BY rs.level, s.full_name;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.get_full_team(p_staff_id uuid)
RETURNS TABLE(staff_id uuid, full_name text, email text, position_title text, department text, level integer, reports_to uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  v_biz := public.assert_staff_in_business(p_staff_id);
  RETURN QUERY
  WITH RECURSIVE t AS (
    SELECT rs.staff_id, rs.manager_id, rs.level, rs.position_title, rs.department, 1 AS depth
    FROM public.reporting_structure rs
    WHERE rs.manager_id = p_staff_id AND rs.is_active = TRUE AND rs.business_id = v_biz
    UNION ALL
    SELECT rs.staff_id, rs.manager_id, rs.level, rs.position_title, rs.department, t.depth + 1
    FROM public.reporting_structure rs
    JOIN t ON rs.manager_id = t.staff_id
    WHERE rs.is_active = TRUE AND rs.business_id = v_biz AND t.depth < 20
  )
  SELECT t.staff_id, s.full_name, s.email, t.position_title, t.department, t.level, t.manager_id
  FROM t JOIN public.staff s ON s.id = t.staff_id
  ORDER BY t.level, s.full_name;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.objective_progress(p_objective_id uuid)
RETURNS numeric
LANGUAGE plpgsql
STABLE SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid; v_prog numeric;
BEGIN
  SELECT so.business_id INTO v_biz FROM public.strategic_objectives so WHERE so.id = p_objective_id;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  SELECT CASE WHEN SUM(kr.weight) = 0 THEN NULL
              ELSE SUM(kr.progress * kr.weight) / SUM(kr.weight) END
  INTO v_prog
  FROM public.key_results kr
  WHERE kr.objective_id = p_objective_id AND kr.business_id = v_biz;
  RETURN v_prog;
END;
$fn$;
CREATE OR REPLACE FUNCTION public.acknowledge_recommendation(p_claim_id uuid, p_by uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT c.business_id INTO v_biz FROM public.claims c
    WHERE c.id = p_claim_id AND c.claim_type = 'RECOMMENDATION';
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.claims
    SET status = 'acknowledged', acknowledged_at = NOW(),
        acknowledged_by = COALESCE(p_by, auth.uid())
    WHERE id = p_claim_id AND claim_type = 'RECOMMENDATION' AND status = 'issued';
END;
$fn$;

CREATE OR REPLACE FUNCTION public.set_recommendation_decision(p_claim_id uuid, p_accepted boolean, p_by uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT c.business_id INTO v_biz FROM public.claims c
    WHERE c.id = p_claim_id AND c.claim_type = 'RECOMMENDATION';
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.claims
    SET status = CASE WHEN p_accepted THEN 'accepted' ELSE 'rejected' END,
        acknowledged_at = COALESCE(acknowledged_at, NOW()),
        acknowledged_by = COALESCE(acknowledged_by, p_by, auth.uid())
    WHERE id = p_claim_id AND claim_type = 'RECOMMENDATION'
      AND status IN ('issued','acknowledged');
END;
$fn$;

CREATE OR REPLACE FUNCTION public.mark_recommendation_acted(p_claim_id uuid, p_action_type text, p_action_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT c.business_id INTO v_biz FROM public.claims c
    WHERE c.id = p_claim_id AND c.claim_type = 'RECOMMENDATION';
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.claims
    SET status = 'acted', action_type = p_action_type, linked_action_id = p_action_id,
        action_taken_at = NOW()
    WHERE id = p_claim_id AND claim_type = 'RECOMMENDATION' AND status = 'accepted';
END;
$fn$;

CREATE OR REPLACE FUNCTION public.record_recommendation_outcome(p_claim_id uuid, p_actual_impact jsonb)
RETURNS TABLE(id uuid, accuracy numeric)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE c RECORD; v_biz uuid; v_pred numeric; v_act numeric; v_acc numeric;
BEGIN
  SELECT * INTO c FROM public.claims WHERE claims.id = p_claim_id AND claim_type = 'RECOMMENDATION';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  v_biz := c.business_id;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.claims
    SET actual_impact = p_actual_impact, status = 'outcome_recorded',
        outcome_recorded_at = NOW(), actual_outcome = p_actual_impact
    WHERE claims.id = p_claim_id;
  v_pred := NULLIF((c.expected_impact ->> 'amount')::numeric, NULL);
  v_act  := NULLIF((p_actual_impact ->> 'amount')::numeric, NULL);
  IF v_pred IS NOT NULL AND v_act IS NOT NULL AND v_pred <> 0 THEN
    v_acc := GREATEST(0, 1 - abs(v_pred - v_act) / abs(v_pred));
  END IF;
  RETURN QUERY SELECT p_claim_id, v_acc;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.update_leave_balance(p_staff_id uuid, p_leave_type_id uuid, p_days numeric, p_type text DEFAULT 'approve'::text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  v_biz := public.assert_staff_in_business(p_staff_id);
  IF NOT EXISTS (SELECT 1 FROM public.leave_types lt
                 WHERE lt.id = p_leave_type_id AND lt.business_id = v_biz) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF p_type = 'approve' THEN
    UPDATE public.leave_balances SET used_days = used_days + p_days,
           pending_days = GREATEST(pending_days - p_days, 0), updated_at = NOW()
     WHERE staff_id = p_staff_id AND leave_type_id = p_leave_type_id
       AND year = EXTRACT(YEAR FROM NOW())::int;
  ELSIF p_type = 'reject' THEN
    UPDATE public.leave_balances SET pending_days = GREATEST(pending_days - p_days, 0), updated_at = NOW()
     WHERE staff_id = p_staff_id AND leave_type_id = p_leave_type_id
       AND year = EXTRACT(YEAR FROM NOW())::int;
  ELSIF p_type = 'pending' THEN
    UPDATE public.leave_balances SET pending_days = pending_days + p_days, updated_at = NOW()
     WHERE staff_id = p_staff_id AND leave_type_id = p_leave_type_id
       AND year = EXTRACT(YEAR FROM NOW())::int;
  END IF;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.deny_time_off(p_request_id uuid, p_reason text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT r.business_id INTO v_biz FROM public.time_off_requests r WHERE r.id = p_request_id;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  PERFORM public.assert_business_access(v_biz);
  UPDATE public.time_off_requests
    SET status = 'denied', denial_reason = p_reason
    WHERE id = p_request_id AND business_id = v_biz;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.submit_timesheet(p_timesheet_id uuid, p_submitter_id uuid)
RETURNS TABLE(id uuid, status text, approval_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE ts RECORD; v_biz uuid; appr_id uuid;
BEGIN
  SELECT * INTO ts FROM public.timesheets WHERE timesheets.id = p_timesheet_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  v_biz := ts.business_id;
  PERFORM public.assert_business_access(v_biz);
  IF NOT EXISTS (SELECT 1 FROM public.staff s
                 WHERE s.id = p_submitter_id AND s.business_id = v_biz
                   AND s.user_id = auth.uid()) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF ts.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state';
  END IF;
  PERFORM public.recompute_timesheet_totals(p_timesheet_id);
  INSERT INTO public.approvals (business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description)
  VALUES (ts.business_id, 'timesheet', ts.id, p_submitter_id, 1, 1, 'pending',
    'Timesheet ' || ts.week_start || ' to ' || ts.week_end)
  RETURNING id INTO appr_id;
  UPDATE public.timesheets
    SET status = 'submitted', submitted_at = NOW(), approval_id = appr_id
    WHERE timesheets.id = p_timesheet_id;
  UPDATE public.time_entries SET status = 'stopped'
    WHERE timesheet_id = p_timesheet_id;
  RETURN QUERY SELECT t.id, t.status, t.approval_id
  FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid; mins integer; bill_mins integer;
BEGIN
  SELECT t.business_id INTO v_biz FROM public.timesheets t WHERE t.id = p_timesheet_id;
  IF v_biz IS NOT NULL THEN
    PERFORM public.assert_business_access(v_biz);
  END IF;
  SELECT COALESCE(SUM(COALESCE(manual_minutes,
           CASE WHEN end_time IS NOT NULL THEN (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::int ELSE 0 END)), 0)
  INTO mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';
  SELECT COALESCE(SUM(CASE WHEN billable THEN COALESCE(manual_minutes,
           CASE WHEN end_time IS NOT NULL THEN (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::int ELSE 0 END) ELSE 0 END), 0)
  INTO bill_mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';
  UPDATE public.timesheets
    SET total_minutes = mins, billable_minutes = bill_mins
    WHERE timesheets.id = p_timesheet_id;
END;
$fn$;
CREATE OR REPLACE FUNCTION public.increment_saved_search_use(p_search_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_biz uuid;
BEGIN
  SELECT ss.business_id INTO v_biz FROM public.saved_searches ss WHERE ss.id = p_search_id;
  IF v_biz IS NULL OR NOT public.is_business_member(v_biz) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.saved_searches
    SET use_count = use_count + 1, updated_at = NOW()
    WHERE id = p_search_id AND business_id = v_biz;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.mark_notification_read(p_notification_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.notifications
    SET read = TRUE, read_at = NOW()
    WHERE id = p_notification_id AND user_id = p_user_id;
  RETURN TRUE;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.award_xp(p_user_id uuid, p_xp_amount integer, p_action_type text, p_description text DEFAULT NULL::text)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_new_xp integer; v_new_level integer;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE public.user_xp SET xp_total = xp_total + p_xp_amount, updated_at = NOW()
    WHERE user_id = p_user_id;
  SELECT xp_total INTO v_new_xp FROM public.user_xp WHERE user_id = p_user_id;
  v_new_level := public.calculate_level(v_new_xp);
  UPDATE public.user_xp SET level = v_new_level WHERE user_id = p_user_id;
  INSERT INTO public.xp_transactions (user_id, xp_amount, action_type, description)
  VALUES (p_user_id, p_xp_amount, p_action_type, p_description);
  RETURN v_new_xp;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.unlock_achievement(p_user_id uuid, p_achievement_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_xp_reward integer;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  SELECT xp_reward INTO v_xp_reward FROM public.achievements WHERE id = p_achievement_id;
  INSERT INTO public.user_achievements (user_id, achievement_id)
  VALUES (p_user_id, p_achievement_id)
  ON CONFLICT DO NOTHING;
  IF v_xp_reward > 0 THEN
    PERFORM public.award_xp(p_user_id, v_xp_reward, 'achievement', 'Achievement unlocked');
  END IF;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.update_streak(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
DECLARE v_last_active date; v_today date := CURRENT_DATE;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  SELECT last_active_date INTO v_last_active FROM public.user_xp WHERE user_id = p_user_id;
  IF v_last_active IS NULL THEN
    UPDATE public.user_xp SET streak_days = 1, last_active_date = v_today, longest_streak = 1 WHERE user_id = p_user_id;
  ELSIF v_last_active = v_today - 1 THEN
    UPDATE public.user_xp SET streak_days = streak_days + 1, last_active_date = v_today,
           longest_streak = GREATEST(longest_streak, streak_days + 1)
     WHERE user_id = p_user_id;
  ELSIF v_last_active < v_today - 1 THEN
    UPDATE public.user_xp SET streak_days = 1, last_active_date = v_today WHERE user_id = p_user_id;
  END IF;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.increment_user_learning(p_user_id uuid, p_field text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','pg_temp'
AS $fn$
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF p_field = 'suggestions_accepted' THEN
    UPDATE public.user_learning SET avg_actions_per_session = avg_actions_per_session + 1, updated_at = NOW()
      WHERE user_id = p_user_id;
  ELSE
    UPDATE public.user_learning
      SET top_features = jsonb_set(COALESCE(top_features, '[]'::jsonb), ARRAY[p_field],
            to_jsonb(COALESCE((top_features ->> p_field)::int, 0) + 1)), updated_at = NOW()
      WHERE user_id = p_user_id;
  END IF;
END;
$fn$;

DO $guard$
DECLARE r record;
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname IN (
      'get_account_balance','get_direct_reports','get_full_team','objective_progress',
      'acknowledge_recommendation','set_recommendation_decision','mark_recommendation_acted','record_recommendation_outcome',
      'update_leave_balance','deny_time_off','submit_timesheet','recompute_timesheet_totals',
      'increment_saved_search_use','mark_notification_read','award_xp','unlock_achievement',
      'update_streak','increment_user_learning','assert_staff_in_business'
    )
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', r.sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
    EXCEPTION WHEN undefined_object THEN NULL;
    END;
  END LOOP;
END;
$guard$;
