-- Forward security closure for the legacy migration replay regression.
-- Migration 041 reintroduces a world-open user_xp policy. Migration 074 is
-- intended to remove it, but its replay can stop before reaching user_xp.
-- Keep this additive, last-sorting closure instead of rewriting old migrations.

BEGIN;

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow all on user_xp" ON public.user_xp;
DROP POLICY IF EXISTS "XP own" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert own XP" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_select" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_insert" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_update" ON public.user_xp;
DROP POLICY IF EXISTS "user_xp_own_delete" ON public.user_xp;

CREATE POLICY "user_xp_own_select"
  ON public.user_xp FOR SELECT
  USING (user_id = auth.uid());

CREATE POLICY "user_xp_own_insert"
  ON public.user_xp FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "user_xp_own_update"
  ON public.user_xp FOR UPDATE
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "user_xp_own_delete"
  ON public.user_xp FOR DELETE
  USING (user_id = auth.uid());


-- The same replay ordering can reinstall the unguarded SQL definition of
-- intelligence_capacity after the earlier guarded definition is skipped.
-- Reassert the guarded PL/pgSQL definition last, preserving the established
-- result contract while enforcing membership before reading tenant workload.
CREATE OR REPLACE FUNCTION public.intelligence_capacity(p_business_id uuid)
RETURNS TABLE (
  staff_id uuid,
  open_tasks integer,
  open_tickets integer,
  total_load integer,
  business_avg_load numeric,
  variance_label text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $avenize_intelligence_capacity$
BEGIN
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH loads AS (
    SELECT s.id AS staff_id,
           COUNT(DISTINCT t.id) FILTER (WHERE t.status NOT IN ('done','completed','cancelled','canceled')) AS open_tasks,
           COUNT(DISTINCT tk.id) FILTER (WHERE tk.status NOT IN ('resolved','closed','cancelled','canceled')) AS open_tickets
    FROM public.staff s
    LEFT JOIN public.tasks t ON t.assignee_id = s.id AND t.business_id = p_business_id
    LEFT JOIN public.tickets tk ON tk.assignee_id = s.id AND tk.business_id = p_business_id
    WHERE s.business_id = p_business_id
    GROUP BY s.id
  ),
  agg AS (
    SELECT AVG(COALESCE(open_tasks,0) + COALESCE(open_tickets,0)) AS avg_load
    FROM loads
  )
  SELECT l.staff_id,
         COALESCE(l.open_tasks,0)::integer,
         COALESCE(l.open_tickets,0)::integer,
         (COALESCE(l.open_tasks,0) + COALESCE(l.open_tickets,0))::integer,
         agg.avg_load,
         CASE
           WHEN COALESCE(l.open_tasks,0) + COALESCE(l.open_tickets,0) > agg.avg_load * 1.5 THEN 'overloaded'
           WHEN COALESCE(l.open_tasks,0) + COALESCE(l.open_tickets,0) < agg.avg_load * 0.5 THEN 'underutilized'
           ELSE 'normal'
         END
  FROM loads l CROSS JOIN agg;
END;
$avenize_intelligence_capacity$;

REVOKE ALL ON FUNCTION public.intelligence_capacity(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.intelligence_capacity(uuid) TO authenticated, service_role;


-- Close the concrete unguarded last-definition found in the systemic RPC scan:
-- current_metrics is SECURITY DEFINER and the fallback definition previously
-- filtered only by caller-supplied business_id. Enforce active staff membership
-- inside the function, not only in frontend callers.
CREATE OR REPLACE FUNCTION public.current_metrics(p_business_id uuid)
RETURNS TABLE(
  metric_key text,
  name text,
  category text,
  unit text,
  formula text,
  current_value numeric,
  previous_value numeric,
  change_percent numeric,
  sample_size integer,
  confidence text,
  insufficient_note text,
  period text,
  last_calculated_at timestamptz
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $avenize_current_metrics$
  SELECT km.metric_key,
         md.name,
         NULL::text AS category,
         md.unit,
         md.formula,
         km.current_value,
         km.previous_value,
         km.change_percent,
         km.sample_size,
         km.confidence,
         md.insufficient_note,
         md.period,
         km.last_calculated_at
  FROM public.kpi_metrics km
  LEFT JOIN public.metric_definitions md ON md.key = km.metric_key
  WHERE km.business_id = p_business_id
    AND EXISTS (
      SELECT 1
      FROM public.staff s
      WHERE s.business_id = p_business_id
        AND s.user_id = auth.uid()
        AND s.active = true
    )
  ORDER BY md.name;
$avenize_current_metrics$;

REVOKE ALL ON FUNCTION public.current_metrics(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_metrics(uuid) TO authenticated, service_role;

COMMIT;
