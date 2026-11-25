-- =====================================================================
-- AVZ-15 / AVZ-14 repair: convenience_index() raised 42702 for every
-- legitimate caller.
--
--     column reference "workflow" is ambiguous
--
-- convenience_index() RETURNS TABLE(workflow text, ..., automation_rate
-- numeric). A RETURNS TABLE column is an OUT parameter, and in PL/pgSQL an
-- OUT parameter is a variable in scope for the whole body. The RETURN QUERY
-- therefore resolved the bare `workflow` in `SELECT workflow` / `GROUP BY
-- workflow` as the OUT variable, colliding with `friction_metrics.workflow`.
-- `automation_rate` collides the same way inside `avg(automation_rate)`.
-- The statement failed to plan, so the convenience index (workflow runs,
-- abandonment rate, automation rate) was permanently empty. It was never an
-- authorization problem: the error is raised while planning, before any row
-- is read, and it fired for the business owner.
--
-- Scope of this change: qualify the ambiguous table-column references. No
-- other behaviour is altered.
--
-- Preserved from the definition this replaces (the one installed by
-- zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql):
--   * LANGUAGE plpgsql, STABLE, SECURITY DEFINER, owner postgres
--   * the JWT-conditional tenant guard. assert_business_access is granted to
--     service_role only and is reached here through owner rights inside the
--     SECURITY DEFINER body. The `request.jwt.claims` test is retained
--     verbatim so a no-JWT internal caller is still authorised by design
--     (AVZ-11) rather than refused with 42501.
--   * the canonical membership guard, which returns an empty result for a
--     non-member instead of disclosing anything.
--   * the result shape and ordering (ORDER BY 3 = the avg_ms output column,
--     equivalent to the previous `ORDER BY avg_ms DESC NULLS LAST`).
--
-- No GRANT or REVOKE is issued, so the existing privilege set is untouched
-- and no execution privilege is added.
-- =====================================================================

CREATE OR REPLACE FUNCTION public.convenience_index(p_business_id uuid)
 RETURNS TABLE(workflow text, runs integer, avg_ms integer, abandonment numeric, automation_rate numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
AS $function$

BEGIN
  IF (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') IS NOT NULL THEN
    PERFORM public.assert_business_access(p_business_id);
  END IF;
-- Canonical tenant guard: only members of the business may use this RPC (Session-33 security closure).
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT fm.workflow,
         count(*)::INTEGER,
         COALESCE(round(avg(fm.time_to_complete_ms))::INTEGER, 0),
         round((1 - (count(*) FILTER (WHERE fm.completed)::NUMERIC / count(*)))::numeric,3),
         round(avg(fm.automation_rate)::numeric,3)
  FROM public.friction_metrics fm
  WHERE fm.business_id = p_business_id AND fm.recorded_at > now() - interval '30 days'
  GROUP BY fm.workflow ORDER BY 3 DESC NULLS LAST;
END;

$function$;
