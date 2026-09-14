-- Security closure: frontend-callable RPCs must enforce caller identity/tenant/role.
-- Preserve the original implementations under *_internal names and expose only
-- guarded wrappers to authenticated clients.

ALTER FUNCTION public.award_xp_with_streak(UUID, INTEGER, TEXT, TEXT) RENAME TO award_xp_with_streak_internal;
ALTER FUNCTION public.increment_saved_search_use(UUID) RENAME TO increment_saved_search_use_internal;
ALTER FUNCTION public.increment_user_learning(UUID, TEXT) RENAME TO increment_user_learning_internal;
ALTER FUNCTION public.advance_incident(UUID, TEXT) RENAME TO advance_incident_internal;
ALTER FUNCTION public.advance_migration(UUID, TEXT) RENAME TO advance_migration_internal;
ALTER FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) RENAME TO decide_timesheet_internal;

CREATE OR REPLACE FUNCTION public.award_xp_with_streak(
  p_user_id UUID, p_xp_amount INTEGER, p_action TEXT, p_description TEXT DEFAULT NULL
)
RETURNS TABLE(xp_total INTEGER, level INTEGER, streak_days INTEGER, longest_streak INTEGER, last_active_date DATE, leveled_up BOOLEAN)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR p_user_id <> auth.uid() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_xp_amount IS NULL OR p_xp_amount < 0 OR p_xp_amount > 10000 THEN RAISE EXCEPTION 'Invalid XP amount'; END IF;
  RETURN QUERY SELECT * FROM public.award_xp_with_streak_internal(p_user_id, p_xp_amount, p_action, p_description);
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_saved_search_use(p_search_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (SELECT 1 FROM public.saved_searches WHERE id = p_search_id AND user_id = auth.uid()) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;
  PERFORM public.increment_saved_search_use_internal(p_search_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_user_learning(p_user_id UUID, p_field TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR p_user_id <> auth.uid() THEN RAISE EXCEPTION 'Not authorized'; END IF;
  IF p_field IS NULL OR p_field !~ '^[a-zA-Z0-9_]{1,64}$' THEN RAISE EXCEPTION 'Invalid learning field'; END IF;
  PERFORM public.increment_user_learning_internal(p_user_id, p_field);
END;
$$;

CREATE OR REPLACE FUNCTION public.advance_incident(p_incident_id UUID, p_stage TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_business_id UUID; v_role TEXT;
BEGIN
  IF p_stage IS NULL OR p_stage NOT IN ('detected','classified','contained','escalated','recovered','verified','reported','learned') THEN
    RAISE EXCEPTION 'Invalid incident stage';
  END IF;
  SELECT business_id INTO v_business_id FROM public.incidents WHERE id = p_incident_id;
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Incident not found'; END IF;
  SELECT role INTO v_role FROM public.staff WHERE user_id = auth.uid() AND business_id = v_business_id AND active = TRUE LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized'; END IF;
  PERFORM public.advance_incident_internal(p_incident_id, p_stage);
END;
$$;

CREATE OR REPLACE FUNCTION public.advance_migration(p_job_id UUID, p_stage TEXT)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_business_id UUID; v_role TEXT;
BEGIN
  IF p_stage IS NULL OR p_stage NOT IN ('import','map','clean','dedup','validate','reconcile','migrate','verify','activate','done','failed') THEN
    RAISE EXCEPTION 'Invalid migration stage';
  END IF;
  SELECT business_id INTO v_business_id FROM public.migration_jobs WHERE id = p_job_id;
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Migration job not found'; END IF;
  SELECT role INTO v_role FROM public.staff WHERE user_id = auth.uid() AND business_id = v_business_id AND active = TRUE LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN ('owner','admin') THEN RAISE EXCEPTION 'Not authorized'; END IF;
  PERFORM public.advance_migration_internal(p_job_id, p_stage);
END;
$$;

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id UUID, p_decision TEXT, p_approver_id UUID, p_reason TEXT DEFAULT NULL
)
RETURNS TABLE(id UUID, status TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_business_id UUID; v_role TEXT;
BEGIN
  IF p_decision IS NULL OR p_decision NOT IN ('approved','rejected') THEN RAISE EXCEPTION 'Invalid timesheet decision'; END IF;
  SELECT business_id INTO v_business_id FROM public.timesheets WHERE id = p_timesheet_id;
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Timesheet not found'; END IF;
  SELECT role INTO v_role FROM public.staff
    WHERE id = p_approver_id AND user_id = auth.uid() AND business_id = v_business_id AND active = TRUE LIMIT 1;
  IF v_role IS NULL OR v_role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized'; END IF;
  RETURN QUERY SELECT * FROM public.decide_timesheet_internal(p_timesheet_id, p_decision, p_approver_id, p_reason);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.award_xp_with_streak_internal(UUID, INTEGER, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.increment_saved_search_use_internal(UUID) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.increment_user_learning_internal(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.advance_incident_internal(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.advance_migration_internal(UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.decide_timesheet_internal(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.award_xp_with_streak(UUID, INTEGER, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.increment_saved_search_use(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.increment_user_learning(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.advance_incident(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.advance_migration(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) TO authenticated;
