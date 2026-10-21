-- ===========================================================================
-- Organizational write boundary: convergence + lifecycle closure
--   CL-2x (P1, app breakage) and CL-2x-S (P1, mass-assignment hole)
-- ===========================================================================
--
-- TWO DEFECTS, ONE ROOT CAUSE
-- ---------------------------
-- `20260914190000_harden_mass_assignment_column_privileges.sql` replaces the
-- client table-level write grant on `departments`, `teams` and `announcements`
-- with an explicit column allowlist. Migration filenames apply in lexical
-- order, and `9` sorts after `2`, so `998_create_all_missing_tables.sql` line
-- 839 runs AFTER it and reverses the boundary:
--
--     GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public
--       TO authenticated;
--
-- (The sibling closure `zzzzzzzzzzzzzzzzzzzzzzzzz_deny_all_table_privilege_
-- closure.sql` documents the same ordering inversion, but its predicate is
-- deliberately narrow — RLS-enabled tables with NO permissive policy. These
-- three tables carry permissive membership policies, so they are out of scope
-- there and keep the blanket grant.)
--
-- Consequence 1 — SECURITY (measured on a fresh full replay, as `authenticated`):
--     INSERT departments (…, business_id)        -> ACCEPTED
--     UPDATE departments SET is_active = false   -> ACCEPTED (1 row)
-- The column allowlist exists to stop exactly this: its own header names
-- "resurrect a soft-deleted row through `is_active`" as a threat. So on a
-- fully-migrated database the mass-assignment boundary is not in force at all.
-- On a database migrated from the *drifted* production shape it is in force,
-- because 998 never ran there. Two production databases, two different
-- security postures, decided by history rather than by the schema.
--
-- Consequence 2 — APP BREAKAGE (measured on the drift-recovered database, which
-- is what the reviewed convergence set produces):
--     INSERT departments/teams/announcements (app shape) -> permission denied
--     UPDATE departments SET is_active = false            -> permission denied
--     DELETE FROM teams                                   -> permission denied
-- which breaks Organization / Departments create, edit and delete — a core
-- journey. `tests/database/37_departments_duplicate_column_guard.sql` fails
-- there. A converged database must not be LESS capable than a drifted one.
--
-- THE FIX
-- -------
-- The allowlist is the correct posture, so it is re-asserted here rather than
-- weakened, and the app is brought into compliance with it:
--
--   1. Client inserts stop naming server-derived columns. The insert trigger
--      `enforce_tenant_insert_ownership()` already overwrites `business_id`
--      and `author_id` unconditionally, so a client-supplied value was
--      discarded anyway — sending it was useless and, under the allowlist,
--      fatal. Fixed in the client (Organization/Departments/Operations).
--
--   2. Removal moves to `deactivate_org_unit`, a guarded SECURITY DEFINER
--      lifecycle RPC. Granting the raw `is_active` column back would be LOOSER
--      than the pre-existing state: the legacy `Staff access departments`
--      policy is `FOR ALL`, so any staff member could write it. The RPC is
--      strictly tighter than both the full chain and the drifted database.
--
--   3. Hard DELETE of a team is replaced by the same soft-delete path, so
--      DELETE never needs re-granting. The converged database ends STRICTER
--      than the historical one for every column and verb.
--
-- Sorts last (21 z's) so it lands after the allowlist it depends on regardless
-- of which set is applied, and after 998 in a full replay.
-- ===========================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Re-assert the write boundary (idempotent; the allowlist is re-stated so
--    this file is self-contained whichever way the roles were granted before).
--    Column lists are copied from 20260914190000 — the editable fields each
--    page actually sends. `is_active`, `business_id`, `id`, `created_at`,
--    `updated_at`, `author_id`, `status`, `view_count` and the canonical
--    duplicate pair (`parent_department_id`, `head_staff_id`) stay reserved to
--    the server.
-- ---------------------------------------------------------------------------
REVOKE INSERT, UPDATE, DELETE ON TABLE public.departments FROM anon, authenticated;
GRANT INSERT (name, code, color, parent_id, description) ON TABLE public.departments TO authenticated;
GRANT UPDATE (name, code, color, parent_id, head_id, description) ON TABLE public.departments TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.teams FROM anon, authenticated;
GRANT INSERT (name, code, color, department_id, description) ON TABLE public.teams TO authenticated;
GRANT UPDATE (name, code, color, department_id, lead_id, description) ON TABLE public.teams TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.announcements FROM anon, authenticated;
GRANT INSERT (title, content, category, priority, target_audience, target_department_id,
              target_staff_ids, attachments, is_pinned, is_dismissible, expires_at,
              start_date, end_date)
  ON TABLE public.announcements TO authenticated;
GRANT UPDATE (title, content, category, priority, target_audience, target_department_id,
              target_staff_ids, attachments, is_pinned, is_dismissible, expires_at,
              start_date, end_date)
  ON TABLE public.announcements TO authenticated;
GRANT DELETE ON TABLE public.announcements TO authenticated;

-- ---------------------------------------------------------------------------
-- 2. Guarded organizational lifecycle: soft-delete a department or team.
--
-- Mirrors the proven `deactivate_staff` idiom: resolve the caller's own staff
-- row, check the role rung, then restrict the update to the caller's business.
-- A soft-deleted row stays for history and can be restored; nothing is
-- destroyed, so no DELETE grant is needed anywhere.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.deactivate_org_unit(
  p_unit_id uuid,
  p_unit_type text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_actor   public.staff%ROWTYPE;
  v_type    text := lower(coalesce(p_unit_type, ''));
  v_active  boolean;
  v_updated integer;
BEGIN
  IF v_type NOT IN ('department', 'team') THEN
    RAISE EXCEPTION 'Unknown organizational unit type: %', p_unit_type
      USING errcode = '22023';
  END IF;

  -- Selecting from `staff` directly (rather than joining `get_current_staff()`
  -- into a %ROWTYPE) keeps the assignment positional and unambiguous.
  SELECT * INTO v_actor
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'No active business membership for this session.'
      USING errcode = '42501';
  END IF;

  IF v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to remove an organizational unit.'
      USING errcode = '42501';
  END IF;

  IF v_type = 'department' THEN
    -- Read the current state in the same scope the write will use. An absent row
    -- and a row belonging to another business both yield NULL here AND in the
    -- update below, so neither can be distinguished from the response — the
    -- cross-tenant oracle is closed by construction, not by the message.
    SELECT COALESCE(is_active, true) INTO v_active
      FROM public.departments
     WHERE id = p_unit_id AND business_id = v_actor.business_id;

    IF v_active IS NULL THEN
      RAISE EXCEPTION 'Organizational unit not found in your business.'
        USING errcode = 'P0002';
    END IF;

    -- Retire only when currently active. Retiring an already-retired unit is a
    -- no-op that still reports success, so a double-tap or a client retry does
    -- not surface a false failure for an action that already took effect.
    UPDATE public.departments
       SET is_active = false, updated_at = now()
     WHERE id = p_unit_id
       AND business_id = v_actor.business_id
       AND COALESCE(is_active, true);
  ELSE
    SELECT COALESCE(is_active, true) INTO v_active
      FROM public.teams
     WHERE id = p_unit_id AND business_id = v_actor.business_id;

    IF v_active IS NULL THEN
      RAISE EXCEPTION 'Organizational unit not found in your business.'
        USING errcode = 'P0002';
    END IF;

    UPDATE public.teams
       SET is_active = false, updated_at = now()
     WHERE id = p_unit_id
       AND business_id = v_actor.business_id
       AND COALESCE(is_active, true);
  END IF;

  GET DIAGNOSTICS v_updated = ROW_COUNT;

  RETURN jsonb_build_object('deactivated', true, 'unit_type', v_type,
                            'unit_id', p_unit_id,
                            'changed', v_updated > 0);
END;
$function$;

COMMENT ON FUNCTION public.deactivate_org_unit(uuid, text) IS
  'Security boundary: the only client-reachable writer of departments/teams.is_active. '
  'Requires owner/admin/manager in the caller''s own business, so an org unit cannot be '
  'retired across tenants and ordinary staff cannot retire one.';

REVOKE ALL ON FUNCTION public.deactivate_org_unit(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.deactivate_org_unit(uuid, text) TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. `comment_attachments`: drop the residual UPDATE privilege.
--
-- Convergence, same class as sections 1 and 2 but for a table the allowlist
-- migration does not name. `20261008200000_shadowed_schema_column_repair.sql`
-- deliberately grants `SELECT, INSERT, DELETE` and omits UPDATE. In the full
-- chain 998's blanket grant puts UPDATE back, while the reviewed convergence set
-- (where 998 is not replayed) leaves it absent — so the two databases disagree.
--
-- UPDATE is unreachable either way: the table has read/insert/delete policies and
-- NO update policy, so a client UPDATE affects 0 rows, and no frontend call site
-- updates it (`CommentsAndTimeline.tsx` selects and inserts only). Revoking it is
-- therefore behaviour-neutral today and closes the identical latent-privilege
-- shape CL-28 describes: the day someone adds a permissive UPDATE policy, the
-- residual grant would silently become live.
-- ---------------------------------------------------------------------------
REVOKE UPDATE ON TABLE public.comment_attachments FROM anon, authenticated;

COMMIT;
