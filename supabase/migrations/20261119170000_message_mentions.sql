-- Add permission-safe @mentions to internal channel messages.
ALTER TABLE public.messages
  ADD COLUMN IF NOT EXISTS mentions uuid[] NOT NULL DEFAULT '{}'::uuid[];

COMMENT ON COLUMN public.messages.mentions IS
  'User IDs mentioned in this message. The trigger keeps only active members who can access the message channel.';

CREATE OR REPLACE FUNCTION public.sanitize_message_mentions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id uuid;
  v_channel_type text;
  v_sender_user_id uuid;
BEGIN
  SELECT c.business_id, c.type
    INTO v_business_id, v_channel_type
    FROM public.channels AS c
   WHERE c.id = NEW.channel_id;

  SELECT s.user_id
    INTO v_sender_user_id
    FROM public.staff AS s
   WHERE s.id = NEW.sender_id;

  NEW.mentions := ARRAY(
    SELECT DISTINCT s.user_id
      FROM public.staff AS s
     WHERE s.business_id = v_business_id
       AND s.is_active = true
       AND s.user_id = ANY(COALESCE(NEW.mentions, '{}'::uuid[]))
       AND s.user_id IS DISTINCT FROM v_sender_user_id
       AND (
         v_channel_type = 'public'
         OR EXISTS (
           SELECT 1
             FROM public.channel_members AS cm
            WHERE cm.channel_id = NEW.channel_id
              AND cm.staff_id = s.id
         )
       )
  );

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_sanitize_message_mentions ON public.messages;
CREATE TRIGGER trg_sanitize_message_mentions
  BEFORE INSERT OR UPDATE OF mentions
  ON public.messages
  FOR EACH ROW
  EXECUTE FUNCTION public.sanitize_message_mentions();

CREATE OR REPLACE FUNCTION public.notify_message_mentions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_user_id uuid;
  v_business_id uuid;
BEGIN
  IF COALESCE(array_length(NEW.mentions, 1), 0) = 0 THEN
    RETURN NEW;
  END IF;

  SELECT c.business_id
    INTO v_business_id
    FROM public.channels AS c
   WHERE c.id = NEW.channel_id;

  FOREACH v_user_id IN ARRAY NEW.mentions LOOP
    IF EXISTS (
      SELECT 1
        FROM public.notification_preferences AS np
       WHERE np.user_id = v_user_id
         AND np.mentions = false
    ) THEN
      CONTINUE;
    END IF;

    -- Re-check active membership and channel visibility before sending.
    IF NOT EXISTS (
      SELECT 1
        FROM public.staff AS s
        JOIN public.channels AS c ON c.id = NEW.channel_id
       WHERE s.user_id = v_user_id
         AND s.business_id = v_business_id
         AND s.is_active = true
         AND (
           c.type = 'public'
           OR EXISTS (
             SELECT 1
               FROM public.channel_members AS cm
              WHERE cm.channel_id = c.id
                AND cm.staff_id = s.id
           )
         )
    ) THEN
      CONTINUE;
    END IF;

    -- Include both tenant and recipient identities. The notification
    -- recipient guard requires business_id, staff_id and user_id to agree.
    INSERT INTO public.notifications (
      business_id, staff_id, user_id, type, title, body, message,
      category, channel, data, priority
    )
    SELECT
      v_business_id,
      s.id,
      s.user_id,
      'mention',
      'You were mentioned in a message',
      'You were mentioned in a channel message.',
      'You were mentioned in a channel message.',
      'social',
      'in_app',
      jsonb_build_object(
        'message_id', NEW.id,
        'channel_id', NEW.channel_id,
        'business_id', v_business_id
      ),
      'normal'
    FROM public.staff AS s
    WHERE s.user_id = v_user_id
      AND s.business_id = v_business_id
      AND s.is_active = true;
  END LOOP;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_notify_message_mentions ON public.messages;
CREATE TRIGGER trg_notify_message_mentions
  AFTER INSERT ON public.messages
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_message_mentions();

REVOKE ALL ON FUNCTION public.sanitize_message_mentions() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.notify_message_mentions() FROM PUBLIC, anon, authenticated;
