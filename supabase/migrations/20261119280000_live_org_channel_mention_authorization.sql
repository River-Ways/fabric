-- Enforce live organization-channel membership when sanitizing mentions.
-- A stale channel_members projection must not notify a former assignee after
-- the assignment end date has passed.
BEGIN;

CREATE OR REPLACE FUNCTION public.can_staff_access_channel(
  p_staff_id uuid,
  p_channel_id uuid
)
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
        ON s.id = p_staff_id
       AND s.business_id = c.business_id
       AND s.is_active = true
     WHERE c.id = p_channel_id
       AND (
         (c.scope_type IS NULL AND (
           (c.type = 'public')
           OR EXISTS (
             SELECT 1 FROM public.channel_members cm
              WHERE cm.channel_id = c.id AND cm.staff_id = s.id
           )
         ))
         OR (c.scope_type = 'team' AND (
           s.role IN ('owner', 'admin', 'manager')
           OR EXISTS (
             SELECT 1 FROM public.teams t
              WHERE t.id = c.scope_id AND t.business_id = c.business_id
                AND t.is_active = true AND t.lead_id = s.id
           )
           OR EXISTS (
             SELECT 1 FROM public.staff_assignments a
              JOIN public.teams t ON t.id = a.team_id
             WHERE a.staff_id = s.id AND a.team_id = c.scope_id
               AND a.is_active = true
               AND a.start_date <= CURRENT_DATE
               AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
               AND t.business_id = c.business_id AND t.is_active = true
           )
         ))
         OR (c.scope_type = 'department' AND (
           s.role IN ('owner', 'admin', 'manager')
           OR EXISTS (
             SELECT 1 FROM public.departments d
              WHERE d.id = c.scope_id AND d.business_id = c.business_id
                AND d.is_active = true AND d.head_staff_id = s.id
           )
           OR EXISTS (
             SELECT 1 FROM public.staff_assignments a
              JOIN public.departments d ON d.id = a.department_id
             WHERE a.staff_id = s.id AND a.department_id = c.scope_id
               AND a.is_active = true
               AND a.start_date <= CURRENT_DATE
               AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
               AND d.business_id = c.business_id AND d.is_active = true
           )
         ))
       )
  );
$function$;

REVOKE ALL ON FUNCTION public.can_staff_access_channel(uuid, uuid)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sanitize_message_mentions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_sender_user_id uuid;
BEGIN
  SELECT s.user_id INTO v_sender_user_id
    FROM public.staff s WHERE s.id = NEW.sender_id;

  NEW.mentions := ARRAY(
    SELECT DISTINCT s.user_id
      FROM public.staff s
     WHERE s.is_active = true
       AND s.user_id = ANY(COALESCE(NEW.mentions, '{}'::uuid[]))
       AND s.user_id IS DISTINCT FROM v_sender_user_id
       AND public.can_staff_access_channel(s.id, NEW.channel_id)
  );
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.notify_message_mentions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid;
  v_business_id uuid;
BEGIN
  IF COALESCE(array_length(NEW.mentions, 1), 0) = 0 THEN
    RETURN NEW;
  END IF;

  SELECT c.business_id INTO v_business_id
    FROM public.channels c WHERE c.id = NEW.channel_id;

  FOREACH v_user_id IN ARRAY NEW.mentions LOOP
    IF EXISTS (
      SELECT 1 FROM public.notification_preferences np
       WHERE np.user_id = v_user_id AND np.mentions = false
    ) THEN
      CONTINUE;
    END IF;

    INSERT INTO public.notifications (
      business_id, staff_id, user_id, type, title, body, message,
      category, channel, data, priority
    )
    SELECT v_business_id, s.id, s.user_id, 'mention',
      'You were mentioned in a message',
      'You were mentioned in a channel message.',
      'You were mentioned in a channel message.',
      'social', 'in_app',
      jsonb_build_object(
        'message_id', NEW.id,
        'channel_id', NEW.channel_id,
        'business_id', v_business_id
      ),
      'normal'
    FROM public.staff s
    WHERE s.user_id = v_user_id
      AND s.business_id = v_business_id
      AND s.is_active = true
      AND public.can_staff_access_channel(s.id, NEW.channel_id);
  END LOOP;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.sanitize_message_mentions() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_message_mentions() FROM PUBLIC, anon, authenticated;

COMMIT;
