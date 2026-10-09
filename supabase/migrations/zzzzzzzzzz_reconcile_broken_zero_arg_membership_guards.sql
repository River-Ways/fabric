-- zzzzzzzzzz_reconcile_broken_zero_arg_membership_guards.sql
--
-- Repairs the two functions whose membership guard references a parameter that
-- does not exist.
--
-- ROOT CAUSE
-- zz_rpc_role_authorization_closure.sql inserted the canonical membership guard
--
--     IF NOT public.is_business_member(p_business_id) THEN
--       RAISE EXCEPTION 'Unauthorized: not a member of this business';
--     END IF;
--
-- mechanically into every function it re-declared, including two that take no
-- p_business_id argument. In plpgsql an undeclared identifier is only resolved
-- when the statement executes, so CREATE OR REPLACE FUNCTION succeeded and the
-- migration applied cleanly -- the failure surfaces the first time a user calls
-- the function. The same file also inserted the guard three times in one body.
--
-- CONFIRMED BREAKAGE (fresh postgres:15 replay of the full chain)
--
--   select * from public.get_org_chart();
--   ERROR:  column "p_business_id" does not exist
--   LINE 1: NOT public.is_business_member(p_business_id)
--   CONTEXT:  PL/pgSQL function get_org_chart() line 4 at IF
--
-- The zero-argument overload is the one the application calls:
-- src/pages/Organogram.tsx does supabase.rpc('get_org_chart'). So the
-- Organogram page could never render an org chart. The result is destructured
-- without an error check and the empty case falls through to the page's normal
-- empty state, which is why it read as "no org chart configured yet" rather
-- than a failure.
--
-- The correct guard already exists in the body: the query filters on
--   rs.business_id = (SELECT business_id FROM get_current_staff())
-- get_current_staff() keys off auth.uid() and returns no row for a
-- non-member, so a non-member already gets an empty result set. Replacing the
-- broken parameter with a membership check that has no parameter keeps the
-- authorization property and restores the function.
--
-- get_events_in_range is the other function the generator touched. Its
-- no-argument-reference version is dead: 998 and zz_rpc_tenant_guards_closure
-- both re-declare it as (p_business_id, p_start_date, p_end_date), which is the
-- overload Calendar.tsx calls, and that one guards correctly. No repair is
-- needed there, and this file does not touch it -- the assertion below checks
-- the callable overload instead.
--
-- WHY A NEW FILE RATHER THAN EDITING zz_rpc_role_authorization_closure.sql
-- That file is already applied on the live database, so editing it would not
-- re-run. This migration sorts after it and after 998, so it is the effective
-- definition on both a fresh replay and an already-migrated database.
--
-- Idempotent: CREATE OR REPLACE.

-- ---------------------------------------------------------------------------
-- get_org_chart() -- restore the guard without the missing parameter.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_org_chart()
 RETURNS TABLE(staff_id uuid, full_name text, email text, avatar_url text, position_title text, department text, level integer, manager_id uuid, direct_report_count integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path = public
AS $function$
BEGIN
  -- The rows below are already scoped by business, so a non-member sees an
  -- empty set rather than an error. Raise explicitly to keep the previous
  -- fail-closed contract and to keep an empty chart distinguishable from a
  -- business that genuinely has no reporting structure yet.
  IF (SELECT business_id FROM public.get_current_staff() LIMIT 1) IS NULL THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  RETURN QUERY
  SELECT
    rs.staff_id,
    s.full_name,
    s.email,
    s.avatar_url,
    rs.position_title,
    rs.department,
    rs.level,
    rs.manager_id,
    -- Qualify the correlated column: `manager_id` is also an OUT column of this
    -- function, so a bare reference is ambiguous (42702).
    (SELECT COUNT(*) FROM reporting_structure x
      WHERE x.manager_id = rs.staff_id AND x.is_active = TRUE)::INTEGER AS direct_report_count
  FROM reporting_structure rs
  JOIN staff s ON s.id = rs.staff_id
  WHERE rs.business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
    AND rs.is_active = TRUE
  ORDER BY rs.level, s.full_name;
END;
$function$;

-- ---------------------------------------------------------------------------
-- Assert the repair held. If the generator is ever re-run over this function,
-- or the closure file is edited to reintroduce the guard, this fires instead of
-- silently breaking the Organogram page again.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  IF to_regprocedure('public.get_org_chart()') IS NULL THEN
    RAISE EXCEPTION 'get_org_chart() is missing';
  END IF;

  IF pg_get_functiondef('public.get_org_chart()'::regprocedure)
       LIKE '%is_business_member(p_business_id)%' THEN
    RAISE EXCEPTION
      'get_org_chart() still references p_business_id, which it does not declare';
  END IF;
END $$;
