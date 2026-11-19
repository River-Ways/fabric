-- Announcement channels are readable by the business. Only owners, admins
-- and managers can publish root announcements. All channel members can reply.
ALTER TABLE public.channels
  ADD COLUMN IF NOT EXISTS is_announcement boolean NOT NULL DEFAULT false;

ALTER TABLE public.messages
  DROP CONSTRAINT IF EXISTS messages_message_type_check;
ALTER TABLE public.messages
  ADD CONSTRAINT messages_message_type_check
  CHECK (message_type IN ('text', 'system', 'file', 'announcement'));

DROP POLICY IF EXISTS "Channels create" ON public.channels;
DROP POLICY IF EXISTS channels_create ON public.channels;
CREATE POLICY channels_create
  ON public.channels
  FOR INSERT
  TO authenticated
  WITH CHECK (
    business_id IN (SELECT business_id FROM public.get_current_staff())
    AND (
      is_announcement = false
      OR EXISTS (
        SELECT 1
          FROM public.get_current_staff() AS current_staff
         WHERE current_staff.business_id = channels.business_id
           AND current_staff.role IN ('owner', 'admin', 'manager')
      )
    )
  );

DROP POLICY IF EXISTS messages_insert ON public.messages;
CREATE POLICY messages_insert
  ON public.messages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    sender_id IN (SELECT id FROM public.get_current_staff())
    AND public.can_access_channel(channel_id)
    AND (
      NOT EXISTS (
        SELECT 1
          FROM public.channels AS c
         WHERE c.id = messages.channel_id
           AND c.is_announcement = true
      )
      OR parent_id IS NOT NULL
      OR EXISTS (
        SELECT 1
          FROM public.get_current_staff() AS current_staff
          JOIN public.channels AS c
            ON c.id = messages.channel_id
           AND c.business_id = current_staff.business_id
         WHERE current_staff.role IN ('owner', 'admin', 'manager')
      )
    )
  );

CREATE OR REPLACE FUNCTION public.auto_join_announcement_channel()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.is_announcement = true THEN
    INSERT INTO public.channel_members (channel_id, staff_id, user_id, role)
    SELECT NEW.id, s.id, s.user_id, 'member'
      FROM public.staff AS s
     WHERE s.business_id = NEW.business_id
       AND s.is_active = true
       AND s.user_id IS NOT NULL
    ON CONFLICT (channel_id, staff_id) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_auto_join_announcement_channel ON public.channels;
CREATE TRIGGER trg_auto_join_announcement_channel
  AFTER INSERT ON public.channels
  FOR EACH ROW
  EXECUTE FUNCTION public.auto_join_announcement_channel();

REVOKE ALL ON FUNCTION public.auto_join_announcement_channel() FROM PUBLIC, anon, authenticated;
