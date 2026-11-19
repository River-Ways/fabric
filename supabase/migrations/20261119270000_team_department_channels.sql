-- Team and department conversations use the canonical staff_assignments relation.
-- Membership is synchronized with active assignments. No parallel team_members table.
BEGIN;

ALTER TABLE public.channels
  ADD COLUMN IF NOT EXISTS scope_type text,
  ADD COLUMN IF NOT EXISTS scope_id uuid;

DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.channels'::regclass
       AND conname = 'channels_org_scope_check'
  ) THEN
    ALTER TABLE public.channels
      ADD CONSTRAINT channels_org_scope_check
      CHECK (
        (scope_type IS NULL AND scope_id IS NULL)
        OR (scope_type IN ('team', 'department') AND scope_id IS NOT NULL
            AND is_private = true)
      );
  END IF;
END
$constraint$;

CREATE UNIQUE INDEX IF NOT EXISTS channels_one_org_scope
  ON public.channels(scope_type, scope_id)
  WHERE scope_type IS NOT NULL;

CREATE OR REPLACE FUNCTION public.is_org_channel_member(p_channel_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.channels c
      JOIN public.staff s
        ON s.user_id = (SELECT auth.uid())
       AND s.business_id = c.business_id
       AND s.is_active = true
     WHERE c.id = p_channel_id
       AND (
         -- Business administrators retain governance access while active.
         s.role IN ('owner', 'admin', 'manager')
         OR
         -- Team leads are authoritative in teams.lead_id. Other members
         -- must hold a current staff_assignments row.
         (c.scope_type = 'team' AND (
           EXISTS (
             SELECT 1 FROM public.teams t
              WHERE t.id = c.scope_id
                AND t.business_id = c.business_id
                AND t.is_active = true
                AND t.lead_id = s.id
           )
           OR EXISTS (
             SELECT 1 FROM public.staff_assignments a
              WHERE a.staff_id = s.id AND a.team_id = c.scope_id
                AND a.is_active = true
                AND a.start_date <= CURRENT_DATE
                AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
                AND EXISTS (
                  SELECT 1 FROM public.teams t
                   WHERE t.id = a.team_id AND t.business_id = c.business_id
                     AND t.is_active = true
                )
           )
         ))
         OR
         -- head_staff_id is the canonical department-head column.
         (c.scope_type = 'department' AND (
           EXISTS (
             SELECT 1 FROM public.departments d
              WHERE d.id = c.scope_id
                AND d.business_id = c.business_id
                AND d.is_active = true
                AND d.head_staff_id = s.id
           )
           OR EXISTS (
             SELECT 1 FROM public.staff_assignments a
              WHERE a.staff_id = s.id AND a.department_id = c.scope_id
                AND a.is_active = true
                AND a.start_date <= CURRENT_DATE
                AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
                AND EXISTS (
                  SELECT 1 FROM public.departments d
                   WHERE d.id = a.department_id AND d.business_id = c.business_id
                     AND d.is_active = true
                )
           )
         ))
       )
  );
$function$;

REVOKE ALL ON FUNCTION public.is_org_channel_member(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_org_channel_member(uuid) TO authenticated;

-- Scoped channels always use live assignment membership. A stale channel_members
-- row cannot preserve access after an assignment ends.
CREATE OR REPLACE FUNCTION public.can_access_channel(p_channel_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.channels c
     WHERE c.id = p_channel_id
       AND (
         (c.scope_type IS NOT NULL AND public.is_org_channel_member(c.id))
         OR
         (c.scope_type IS NULL AND (
           public.is_channel_member(c.id)
           OR (c.type = 'public' AND public.is_business_member(c.business_id))
         ))
       )
  );
$function$;

REVOKE ALL ON FUNCTION public.can_access_channel(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.can_access_channel(uuid) TO authenticated;

-- get_my_channels() is SECURITY DEFINER. Filter through the same live access
-- rule so expired or ended assignments cannot leak channel names or unread
-- counts through the channel-list RPC.
CREATE OR REPLACE FUNCTION public.get_my_channels()
RETURNS TABLE (
  id uuid,
  name text,
  description text,
  type text,
  unread_count bigint,
  last_message_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_staff_id uuid;
BEGIN
  SELECT s.id INTO v_staff_id
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.is_active = true
   LIMIT 1;

  IF v_staff_id IS NULL THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT c.id, c.name, c.description, c.type,
         COALESCE((
           SELECT count(*)
             FROM public.messages m
            WHERE m.channel_id = c.id
              AND m.created_at > COALESCE(cr.last_read_at, '1970-01-01'::timestamptz)
              AND m.sender_id IS DISTINCT FROM v_staff_id
         ), 0)::bigint,
         (SELECT m.created_at FROM public.messages m
           WHERE m.channel_id = c.id
           ORDER BY m.created_at DESC LIMIT 1)
    FROM public.channels c
    LEFT JOIN public.channel_reads cr
      ON cr.channel_id = c.id AND cr.staff_id = v_staff_id
   WHERE public.can_access_channel(c.id)
   ORDER BY last_message_at DESC NULLS LAST;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_my_channels() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_channels() TO authenticated;

CREATE OR REPLACE FUNCTION public.sync_org_channel_membership(
  p_staff_id uuid,
  p_team_id uuid DEFAULT NULL,
  p_department_id uuid DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_channel record;
BEGIN
  SELECT * INTO v_staff FROM public.staff WHERE id = p_staff_id;
  IF v_staff.id IS NULL THEN RETURN; END IF;

  FOR v_channel IN
    SELECT c.id, c.scope_type, c.scope_id
      FROM public.channels c
     WHERE c.business_id = v_staff.business_id
       AND (
         (c.scope_type = 'team' AND c.scope_id = p_team_id)
         OR (c.scope_type = 'department' AND c.scope_id = p_department_id)
       )
  LOOP
    IF v_staff.is_active = true AND (
      v_staff.role IN ('owner', 'admin', 'manager')
      OR EXISTS (
      SELECT 1
        FROM public.staff_assignments a
       WHERE a.staff_id = p_staff_id
         AND a.is_active = true
         AND a.start_date <= CURRENT_DATE
         AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
         AND (
           (v_channel.scope_type = 'team' AND a.team_id = v_channel.scope_id
             AND EXISTS (SELECT 1 FROM public.teams t
                          WHERE t.id = a.team_id AND t.business_id = v_staff.business_id
                            AND t.is_active = true))
           OR (v_channel.scope_type = 'department' AND a.department_id = v_channel.scope_id
             AND EXISTS (SELECT 1 FROM public.departments d
                          WHERE d.id = a.department_id AND d.business_id = v_staff.business_id
                            AND d.is_active = true))
         )
    ) OR (
      v_staff.is_active = true AND (
        (v_channel.scope_type = 'team' AND EXISTS (
          SELECT 1 FROM public.teams t
           WHERE t.id = v_channel.scope_id AND t.lead_id = p_staff_id
             AND t.business_id = v_staff.business_id AND t.is_active = true
        ))
        OR (v_channel.scope_type = 'department' AND EXISTS (
          SELECT 1 FROM public.departments d
           WHERE d.id = v_channel.scope_id AND d.head_staff_id = p_staff_id
             AND d.business_id = v_staff.business_id AND d.is_active = true
        ))
      )
    )) AND v_staff.user_id IS NOT NULL THEN
      INSERT INTO public.channel_members(channel_id, staff_id, user_id, role)
      VALUES (v_channel.id, v_staff.id, v_staff.user_id, 'member')
      ON CONFLICT (channel_id, staff_id) DO UPDATE
        SET user_id = EXCLUDED.user_id;
    ELSE
      DELETE FROM public.channel_members
       WHERE channel_id = v_channel.id AND staff_id = p_staff_id;
    END IF;
  END LOOP;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_org_channel_membership(uuid, uuid, uuid)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_staff_assignment_org_channels()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF TG_OP IN ('UPDATE', 'DELETE') THEN
    PERFORM public.sync_org_channel_membership(
      OLD.staff_id, OLD.team_id, OLD.department_id
    );
  END IF;

  IF TG_OP IN ('INSERT', 'UPDATE') THEN
    PERFORM public.sync_org_channel_membership(
      NEW.staff_id, NEW.team_id, NEW.department_id
    );
  END IF;

  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_staff_assignment_org_channels()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS staff_assignments_sync_org_channels ON public.staff_assignments;
CREATE TRIGGER staff_assignments_sync_org_channels
  AFTER INSERT OR UPDATE OF staff_id, team_id, department_id, is_active, start_date, end_date
  OR DELETE ON public.staff_assignments
  FOR EACH ROW EXECUTE FUNCTION public.sync_staff_assignment_org_channels();

-- Leadership fields are authoritative org links too. Keep their channel
-- membership rows synchronized when the lead or department head changes.
CREATE OR REPLACE FUNCTION public.sync_org_channel_leadership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF TG_TABLE_NAME = 'teams' THEN
    IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.lead_id IS NOT NULL THEN
      PERFORM public.sync_org_channel_membership(OLD.lead_id, OLD.id, NULL);
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.lead_id IS NOT NULL THEN
      PERFORM public.sync_org_channel_membership(NEW.lead_id, NEW.id, NULL);
    END IF;
  ELSE
    IF TG_OP IN ('UPDATE', 'DELETE') AND OLD.head_staff_id IS NOT NULL THEN
      PERFORM public.sync_org_channel_membership(OLD.head_staff_id, NULL, OLD.id);
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') AND NEW.head_staff_id IS NOT NULL THEN
      PERFORM public.sync_org_channel_membership(NEW.head_staff_id, NULL, NEW.id);
    END IF;
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_org_channel_leadership()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS teams_sync_org_channel_leadership ON public.teams;
CREATE TRIGGER teams_sync_org_channel_leadership
  AFTER INSERT OR UPDATE OF lead_id, is_active OR DELETE ON public.teams
  FOR EACH ROW EXECUTE FUNCTION public.sync_org_channel_leadership();

DROP TRIGGER IF EXISTS departments_sync_org_channel_leadership ON public.departments;
CREATE TRIGGER departments_sync_org_channel_leadership
  AFTER INSERT OR UPDATE OF head_staff_id, is_active OR DELETE ON public.departments
  FOR EACH ROW EXECUTE FUNCTION public.sync_org_channel_leadership();

-- Staff offboarding or account relinking must clean up scoped membership
-- rows immediately. RLS remains the access boundary; this trigger keeps the
-- membership projection accurate for UI and notification consumers.
CREATE OR REPLACE FUNCTION public.sync_staff_org_channel_memberships()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_scope record;
BEGIN
  DELETE FROM public.channel_members cm
   USING public.channels c
   WHERE c.id = cm.channel_id
     AND cm.staff_id = NEW.id
     AND c.scope_type IS NOT NULL
     AND c.business_id IS DISTINCT FROM NEW.business_id;

  FOR v_scope IN
    SELECT DISTINCT scope_type, scope_id
      FROM (
        SELECT 'team'::text AS scope_type, a.team_id AS scope_id
          FROM public.staff_assignments a
         WHERE a.staff_id = NEW.id AND a.team_id IS NOT NULL
        UNION
        SELECT 'department'::text, a.department_id
          FROM public.staff_assignments a
         WHERE a.staff_id = NEW.id AND a.department_id IS NOT NULL
        UNION
        SELECT 'team'::text, t.id
          FROM public.teams t WHERE t.lead_id = NEW.id
        UNION
        SELECT 'department'::text, d.id
          FROM public.departments d WHERE d.head_staff_id = NEW.id
        UNION
        SELECT c.scope_type, c.scope_id
          FROM public.channel_members cm
          JOIN public.channels c ON c.id = cm.channel_id
         WHERE cm.staff_id = NEW.id AND c.scope_type IS NOT NULL
      ) scopes
  LOOP
    PERFORM public.sync_org_channel_membership(
      NEW.id,
      CASE WHEN v_scope.scope_type = 'team' THEN v_scope.scope_id END,
      CASE WHEN v_scope.scope_type = 'department' THEN v_scope.scope_id END
    );
  END LOOP;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_staff_org_channel_memberships()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS staff_sync_org_channel_memberships ON public.staff;
CREATE TRIGGER staff_sync_org_channel_memberships
  AFTER UPDATE OF is_active, user_id, business_id, role ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.sync_staff_org_channel_memberships();

CREATE OR REPLACE FUNCTION public.create_team_channel(p_team_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_me public.staff%ROWTYPE;
  v_team public.teams%ROWTYPE;
  v_channel_id uuid;
BEGIN
  SELECT * INTO v_me FROM public.staff
   WHERE user_id = (SELECT auth.uid()) AND is_active = true LIMIT 1;
  IF v_me.id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_team FROM public.teams
   WHERE id = p_team_id AND business_id = v_me.business_id AND is_active = true;
  IF v_team.id IS NULL THEN
    RAISE EXCEPTION 'Active team not found.' USING ERRCODE = '42501';
  END IF;

  IF v_me.role NOT IN ('owner', 'admin', 'manager')
     AND v_team.lead_id IS DISTINCT FROM v_me.id
     AND NOT EXISTS (
       SELECT 1 FROM public.staff_assignments a
        WHERE a.staff_id = v_me.id AND a.team_id = v_team.id
          AND a.is_active = true AND a.role_in_dept = 'lead'
          AND a.start_date <= CURRENT_DATE
          AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
     ) THEN
    RAISE EXCEPTION 'You cannot create this team channel.' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channels
    (business_id, name, description, type, is_private, created_by, scope_type, scope_id)
  VALUES
    (v_me.business_id, left('team-' || regexp_replace(lower(v_team.name), '[^a-z0-9_-]+', '-', 'g'), 45) || '-' || substr(v_team.id::text, 1, 8), 'Team conversation', 'private', true,
     v_me.id, 'team', v_team.id)
  ON CONFLICT (scope_type, scope_id) WHERE scope_type IS NOT NULL
  DO UPDATE SET updated_at = now()
  RETURNING id INTO v_channel_id;

  INSERT INTO public.channel_members(channel_id, staff_id, user_id, role)
  VALUES (v_channel_id, v_me.id, v_me.user_id, 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members(channel_id, staff_id, user_id, role)
  SELECT v_channel_id, s.id, s.user_id, 'member'
    FROM public.staff_assignments a
    JOIN public.staff s ON s.id = a.staff_id
   WHERE a.team_id = v_team.id AND a.is_active = true
     AND a.start_date <= CURRENT_DATE
     AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
     AND s.business_id = v_me.business_id AND s.is_active = true
     AND s.user_id IS NOT NULL
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  IF v_team.lead_id IS NOT NULL THEN
    PERFORM public.sync_org_channel_membership(v_team.lead_id, v_team.id, NULL);
  END IF;

  RETURN v_channel_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_department_channel(p_department_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_me public.staff%ROWTYPE;
  v_department public.departments%ROWTYPE;
  v_channel_id uuid;
BEGIN
  SELECT * INTO v_me FROM public.staff
   WHERE user_id = (SELECT auth.uid()) AND is_active = true LIMIT 1;
  IF v_me.id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_department FROM public.departments
   WHERE id = p_department_id AND business_id = v_me.business_id AND is_active = true;
  IF v_department.id IS NULL THEN
    RAISE EXCEPTION 'Active department not found.' USING ERRCODE = '42501';
  END IF;

  IF v_me.role NOT IN ('owner', 'admin', 'manager')
     AND v_department.head_staff_id IS DISTINCT FROM v_me.id THEN
    RAISE EXCEPTION 'You cannot create this department channel.' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.channels
    (business_id, name, description, type, is_private, created_by, scope_type, scope_id)
  VALUES
    (v_me.business_id, left('department-' || regexp_replace(lower(v_department.name), '[^a-z0-9_-]+', '-', 'g'), 45) || '-' || substr(v_department.id::text, 1, 8), 'Department conversation',
     'private', true, v_me.id, 'department', v_department.id)
  ON CONFLICT (scope_type, scope_id) WHERE scope_type IS NOT NULL
  DO UPDATE SET updated_at = now()
  RETURNING id INTO v_channel_id;

  INSERT INTO public.channel_members(channel_id, staff_id, user_id, role)
  VALUES (v_channel_id, v_me.id, v_me.user_id, 'owner')
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  INSERT INTO public.channel_members(channel_id, staff_id, user_id, role)
  SELECT v_channel_id, s.id, s.user_id, 'member'
    FROM public.staff_assignments a
    JOIN public.staff s ON s.id = a.staff_id
   WHERE a.department_id = v_department.id AND a.is_active = true
     AND a.start_date <= CURRENT_DATE
     AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
     AND s.business_id = v_me.business_id AND s.is_active = true
     AND s.user_id IS NOT NULL
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  IF v_department.head_staff_id IS NOT NULL THEN
    PERFORM public.sync_org_channel_membership(v_department.head_staff_id, NULL, v_department.id);
  END IF;

  RETURN v_channel_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_team_channel(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_department_channel(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_team_channel(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_department_channel(uuid) TO authenticated;

COMMIT;
