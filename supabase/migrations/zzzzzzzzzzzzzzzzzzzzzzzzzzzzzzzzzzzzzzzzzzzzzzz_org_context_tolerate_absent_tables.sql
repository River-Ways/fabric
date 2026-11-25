-- CL-53 live defect: my_context() / get_org_chart() raised on a partially-applied chain.
--
-- Measured against production 2026-10-16: `reporting_structure` and
-- `department_members` are ABSENT (their defining migrations are only partially
-- applied), while `my_context` IS deployed and reads both without a guard and
-- without an EXCEPTION handler. Postgres resolves a table reference at
-- execution time, so the function raised `42P01 relation does not exist`
-- instead of returning a context object.
--
-- The failure was silent: src/lib/personalExperience.ts treats any error as
-- "not deployed" and returns null, so the personal workspace strip simply
-- rendered empty. Nothing surfaced the error.
--
-- The fix follows the pattern already used elsewhere in this chain
-- (20261008200500_shadowed_column_repair.sql guards inventory_categories with
-- to_regclass): the optional org blocks are contributed only when their tables
-- exist, and every other part of the context is still returned.
--
-- Deliberately NOT done:
--   * No `CASE` expression -- CASE branches compile together, so naming an
--     absent table inside a CASE still raises. Only a runtime IF avoids it.
--   * No `EXCEPTION WHEN others THEN null` around the whole body -- that would
--     also swallow real authorization failures and mask a broken resolver.
--   * The absent tables are NOT created here. Creating them is a scope decision
--     (CL-53): 40 further objects are absent for the same reason and deciding
--     restore-vs-retire is a product call. This migration only stops the live
--     defect.
--
-- Idempotent: CREATE OR REPLACE, and the guards are runtime checks.

CREATE OR REPLACE FUNCTION public.my_context()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_sid  UUID;
  v_bid  UUID;
  v_role text;
  v_uid  UUID := auth.uid();
  v_out  jsonb;
  v_resp jsonb;
BEGIN
  -- Resolve the caller's own active membership (canonical resolver shapes).
  SELECT s.id, s.business_id, s.role
    INTO v_sid, v_bid, v_role
  FROM public.staff s
  WHERE s.user_id = v_uid
    AND coalesce(s.active, true) = true
  ORDER BY s.created_at ASC
  LIMIT 1;

  -- No active membership → honest empty context, no error, nothing leaked.
  IF v_sid IS NULL THEN
    RETURN jsonb_build_object(
      'identity', jsonb_build_object('user_id', v_uid),
      'membership', jsonb_build_object('has_membership', false)
    );
  END IF;

  -- Responsibilities from tables that are always present. These are the
  -- canonical org primitives, not the reporting graph.
  v_resp := jsonb_build_object(
    'departments_headed', COALESCE((
      SELECT jsonb_agg(name) FROM public.departments
      WHERE business_id = v_bid AND head_staff_id = v_sid
    ), '[]'::jsonb),
    'teams_headed', COALESCE((
      SELECT jsonb_agg(name) FROM public.teams
      WHERE business_id = v_bid AND lead_id = v_sid
    ), '[]'::jsonb),
    'secondary_roles', COALESCE((
      SELECT jsonb_agg(r.role) FROM public.staff_secondary_roles r
      WHERE r.staff_id = v_sid
    ), '[]'::jsonb)
  );

  -- Reporting lines: only when the reporting graph exists. Absent on a
  -- partially-applied chain; the rest of the context stays valid.
  IF to_regclass('public.reporting_structure') IS NOT NULL THEN
    v_resp := jsonb_set(v_resp, '{reports_to}', COALESCE((
      SELECT to_jsonb(array_agg(s2.name ORDER BY s2.name))
      FROM public.reporting_structure rs
      JOIN public.staff s2 ON s2.id = rs.manager_id
      WHERE rs.staff_id = v_sid AND rs.is_active = true
    ), '[]'::jsonb));
    v_resp := jsonb_set(v_resp, '{direct_reports}', COALESCE((
      SELECT to_jsonb(array_agg(s2.name ORDER BY s2.name))
      FROM public.reporting_structure rs
      JOIN public.staff s2 ON s2.id = rs.staff_id
      WHERE rs.manager_id = v_sid AND rs.is_active = true
    ), '[]'::jsonb));
  ELSE
    v_resp := jsonb_set(v_resp, '{reports_to}', '[]'::jsonb);
    v_resp := jsonb_set(v_resp, '{direct_reports}', '[]'::jsonb);
  END IF;

  -- Department memberships: only when that link table exists.
  IF to_regclass('public.department_members') IS NOT NULL THEN
    v_resp := jsonb_set(v_resp, '{department_memberships}', COALESCE((
      SELECT jsonb_agg(d.name)
      FROM public.department_members dm
      JOIN public.departments d ON d.id = dm.department_id
      WHERE dm.staff_id = v_sid
    ), '[]'::jsonb));
  ELSE
    v_resp := jsonb_set(v_resp, '{department_memberships}', '[]'::jsonb);
  END IF;

  SELECT jsonb_build_object(
    'identity', (
      SELECT jsonb_build_object(
        'user_id',     s.user_id,
        'staff_id',    s.id,
        'name',        s.name,
        'email',       s.email,
        'bio',         s.bio
      ) FROM public.staff s WHERE s.id = v_sid
    ),
    'membership', (
      SELECT jsonb_build_object(
        'staff_id',        s.id,
        'business_id',     s.business_id,
        'role',            s.role,
        'active_role',     s.active_role,
        'member_kind',     s.member_kind,
        'job_title',       s.job_title,
        'department',      s.department,
        'onboarding_completed', s.onboarding_completed
      ) FROM public.staff s WHERE s.id = v_sid
    ),
    'responsibilities', v_resp,
    -- Business context (caller's own business only).
    'business', (
      SELECT jsonb_build_object(
        'business_name', b.name,
        'industry',      b.industry,
        'organization_id', b.organization_id,
        'company_size',  (SELECT count(*)::int FROM public.staff s WHERE s.business_id = b.id
                          AND coalesce(s.active, true) = true)
      ) FROM public.businesses b WHERE b.id = v_bid
    ),
    -- Entitlements: the subscription plan + features (authority, not personalization).
    'entitlements', (
      SELECT jsonb_build_object(
        'plan_code', be.plan,
        'features',  be.features
      ) FROM public.business_entitlements be WHERE be.business_id = v_bid
    ),
    -- Workspace: selected tools + pinned items.
    'workspaces', (
      SELECT jsonb_build_object(
        'selected_tools',        COALESCE(ws.selected_tools, '{}'::text[]),
        'selection_completed',   COALESCE(ws.selection_completed, false),
        'pinned_items',          COALESCE((
          SELECT jsonb_agg(jsonb_build_object(
            'entity_type', pi.entity_type,
            'entity_id',   pi.entity_id,
            'pin_label',   pi.pin_label,
            'sort_order',  pi.sort_order
          ) ORDER BY pi.sort_order)
          FROM public.user_pinned_items pi WHERE pi.user_id = v_uid
        ), '[]'::jsonb)
      ) FROM public.user_workspace_selections ws
      WHERE ws.user_id = v_uid AND ws.business_id = v_bid
    ),
    -- Personal preferences.
    'personal', (
      SELECT jsonb_build_object(
        'locale', jsonb_build_object(
          'language',      ul.language,
          'timezone',      ul.timezone,
          'date_format',   ul.date_format,
          'time_format',   ul.time_format
        ),
        'notification', jsonb_build_object(
          'email_enabled',   np.email_enabled,
          'push_enabled',    np.push_enabled,
          'in_app_enabled',  np.in_app_enabled
        )
      )
      FROM public.user_locale ul
      LEFT JOIN public.notification_preferences np ON np.user_id = ul.user_id
      WHERE ul.user_id = v_uid
    ),
    -- Personal AI memory (own rows only): legitimate work-context facts.
    'ai_memory', (
      SELECT COALESCE(jsonb_agg(
        jsonb_build_object('kind', m.kind, 'payload', m.payload, 'source', m.source)
        ORDER BY m.last_seen_at DESC
      ), '[]'::jsonb)
      FROM public.user_ai_memory m WHERE m.user_id = v_uid
    ),
    -- Personal goals: the user's own goals, with an honest progress status.
    'goals', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',         g.id,
        'category',   g.category,
        'title',      g.title,
        'description', g.description,
        'metric_key', g.metric_key,
        'start_value', g.start_value,
        'target_value', g.target_value,
        'current_value', g.current_value,
        'unit',       g.unit,
        'due_on',     g.due_on,
        'status',     g.status,
        'progress_source', g.progress_source
      ) ORDER BY g.created_at DESC), '[]'::jsonb)
      FROM public.user_goals g WHERE g.user_id = v_uid
    )
  ) INTO v_out;

  RETURN v_out;
END;
$fn$;

REVOKE ALL ON FUNCTION public.my_context() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.my_context() TO authenticated;

COMMENT ON FUNCTION public.my_context() IS
  'Server-assembled personal context for the caller. Optional org blocks '
  '(reporting_structure, department_members) are contributed only when present, '
  'so a partially-applied chain returns a partial context instead of raising. '
  'CL-53 live defect fix (2026-10-16).';

-- ---------------------------------------------------------------------------
-- get_org_chart() -- same defect, frontend-referenced.
--
-- zzzzzzzzzz_reconcile_broken_zero_arg_membership_guards.sql restored the guard
-- on this function but not its dependency on reporting_structure, which is
-- absent live. Organogram.tsx calls supabase.rpc('get_org_chart') and ignores
-- the error, so the organogram rendered empty. Same remedy: contribute rows
-- only when the table exists.
--
-- The authorization contract is preserved exactly: a non-member still gets the
-- explicit raise, so "not a member" stays distinguishable from "no reporting
-- structure yet". Only the table-existence case changes behaviour.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_org_chart()
RETURNS TABLE(staff_id uuid, full_name text, email text, avatar_url text,
              position_title text, department text, level integer,
              manager_id uuid, direct_report_count integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_bid uuid;
BEGIN
  SELECT cs.business_id INTO v_bid FROM public.get_current_staff() cs LIMIT 1;

  IF v_bid IS NULL THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  IF to_regclass('public.reporting_structure') IS NULL THEN
    -- No reporting graph on this chain: an empty chart, not an error.
    RETURN;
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
    (SELECT COUNT(*) FROM public.reporting_structure x
      WHERE x.manager_id = rs.staff_id AND x.is_active = TRUE)::INTEGER AS direct_report_count
  FROM public.reporting_structure rs
  JOIN public.staff s ON s.id = rs.staff_id
  WHERE rs.business_id = v_bid
    AND rs.is_active = TRUE
  ORDER BY rs.level, s.full_name;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_org_chart() FROM public, anon;
GRANT EXECUTE ON FUNCTION public.get_org_chart() TO authenticated;

-- ---------------------------------------------------------------------------
-- get_org_chart(p_business_id uuid) -- the tenant-scoped overload. Same root
-- cause, third instance.
--
-- The Session-33 tenant-guard generator produced this overload and it IS
-- deployed, but its body was never executable. It joined
--
--     reporting_channels rc ON rc.staff_id = s.id
--     reporting_assignments ra ON ra.channel_id = rc.channel_id
--
-- `reporting_channels` (023) has no `staff_id` column, and
-- `reporting_assignments` is a PHANTOM: no migration in the chain ever creates
-- it, so it is not even a contract object. It also read `staff.level`, which no
-- migration adds. Postgres resolves all three at execution time, so the
-- function was created cleanly and raised on first call by a member:
--
--     ERROR: column rc.staff_id does not exist
--
-- No caller passes an argument today (Organogram.tsx calls the zero-arg form),
-- so it is latent -- but it is deployed, it is in the contract, and any
-- business-scoped caller would hit it immediately. Repaired by deriving
-- `reports_to` from the canonical `reporting_structure.manager_id`, exactly as
-- the zero-arg overload does, and tolerating that table's absence.
--
-- The return shape is left EXACTLY as it was (`name`/`job_title`/`reports_to`),
-- so an unknown caller cannot be broken by the repair; only the reads change.
-- The guard keeps the generator's own convention (empty result for a
-- non-member), which is fail-closed: no row is leaked either way.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_org_chart(p_business_id uuid)
RETURNS TABLE(staff_id uuid, name text, email text, job_title text,
              department text, role text, avatar_url text, reports_to uuid,
              level integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs
                 WHERE cs.business_id = p_business_id) THEN
    RETURN;
  END IF;

  IF to_regclass('public.reporting_structure') IS NULL THEN
    -- No reporting graph on this chain: an empty chart, not an error.
    RETURN;
  END IF;

  RETURN QUERY
  SELECT s.id, s.name, s.email, s.job_title, s.department, s.role, s.avatar_url,
         rs.manager_id AS reports_to, rs.level
  FROM public.reporting_structure rs
  JOIN public.staff s ON s.id = rs.staff_id
  WHERE rs.business_id = p_business_id
    AND rs.is_active = TRUE
  ORDER BY rs.level NULLS LAST, s.name;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_org_chart(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.get_org_chart(uuid) TO authenticated;

COMMENT ON FUNCTION public.get_org_chart(uuid) IS
  'Tenant-scoped org chart. Repaired 2026-10-16 (CL-53): the generator-produced '
  'body joined a non-existent reporting_channels.staff_id column and the phantom '
  'reporting_assignments table, so it raised on first call. Now derives '
  'reports_to from reporting_structure.manager_id and tolerates its absence.';

