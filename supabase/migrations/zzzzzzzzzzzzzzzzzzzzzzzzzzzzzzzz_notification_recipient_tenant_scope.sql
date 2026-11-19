-- Prevent an authenticated tenant member from injecting notifications into
-- another tenant's user inbox. System workers retain the scheduler path, but
-- the recipient must still be an active member of the target business.
CREATE OR REPLACE FUNCTION public.create_notification(
  p_user_id UUID,
  p_business_id UUID,
  p_title TEXT,
  p_message TEXT,
  p_category public.notification_category,
  p_channel public.notification_channel DEFAULT 'both',
  p_entity_type TEXT DEFAULT NULL,
  p_entity_id UUID DEFAULT NULL,
  p_data JSONB DEFAULT '{}',
  p_action_url TEXT DEFAULT NULL,
  p_action_text TEXT DEFAULT NULL,
  p_scheduled_for TIMESTAMPTZ DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_notification_id UUID;
BEGIN
  IF p_user_id IS NULL OR p_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.business_id = p_business_id
      AND s.user_id = p_user_id
      AND COALESCE(s.is_active, s.active, TRUE) = TRUE
  ) THEN
    RETURN NULL;
  END IF;

  IF NOT public.is_scheduler_context()
     AND NOT EXISTS (
       SELECT 1
       FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.notifications (
    user_id, business_id, title, message, category, channel,
    entity_type, entity_id, data, action_url, action_text, scheduled_for
  ) VALUES (
    p_user_id, p_business_id, p_title, p_message, p_category, p_channel,
    p_entity_type, p_entity_id, p_data, p_action_url, p_action_text, p_scheduled_for
  )
  RETURNING id INTO v_notification_id;

  RETURN v_notification_id;
END;
$function$;

COMMENT ON FUNCTION public.create_notification(
  UUID, UUID, TEXT, TEXT, public.notification_category,
  public.notification_channel, TEXT, UUID, JSONB, TEXT, TEXT, TIMESTAMPTZ
) IS
  'Tenant-scoped notification writer. Recipient must be an active member of the target business; browser callers must also belong to that business. Scheduler callers retain service-role execution.';

REVOKE ALL ON FUNCTION public.create_notification(
  UUID, UUID, TEXT, TEXT, public.notification_category,
  public.notification_channel, TEXT, UUID, JSONB, TEXT, TEXT, TIMESTAMPTZ
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_notification(
  UUID, UUID, TEXT, TEXT, public.notification_category,
  public.notification_channel, TEXT, UUID, JSONB, TEXT, TEXT, TIMESTAMPTZ
) TO authenticated, service_role;
