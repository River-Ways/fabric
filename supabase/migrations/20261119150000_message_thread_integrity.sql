-- Keep channel message threads inside one channel and one reply level.
-- The foreign key proves that a parent exists. It does not prove that the
-- parent belongs to the same channel or is a root message.
CREATE OR REPLACE FUNCTION public.enforce_message_thread_integrity()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_parent_channel_id uuid;
  v_parent_parent_id uuid;
BEGIN
  -- A root message with replies cannot be moved to another channel or turned
  -- into a reply; either operation would orphan or nest its existing thread.
  IF TG_OP = 'UPDATE'
     AND (
       NEW.channel_id IS DISTINCT FROM OLD.channel_id
       OR NEW.parent_id IS DISTINCT FROM OLD.parent_id
     )
     AND EXISTS (
       SELECT 1 FROM public.messages AS child WHERE child.parent_id = OLD.id
     ) THEN
    RAISE EXCEPTION 'A root message with replies cannot change its channel or parent.'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.parent_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT m.channel_id, m.parent_id
    INTO v_parent_channel_id, v_parent_parent_id
    FROM public.messages AS m
   WHERE m.id = NEW.parent_id;

  -- Use one generic failure. Do not reveal whether an inaccessible message id
  -- exists in another private channel.
  IF NOT FOUND OR v_parent_channel_id IS DISTINCT FROM NEW.channel_id THEN
    RAISE EXCEPTION 'Reply target must be in the same channel.'
      USING ERRCODE = '23514';
  END IF;

  IF v_parent_parent_id IS NOT NULL THEN
    RAISE EXCEPTION 'A reply must reference a root message.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS messages_thread_integrity ON public.messages;
CREATE TRIGGER messages_thread_integrity
  BEFORE INSERT OR UPDATE OF channel_id, parent_id
  ON public.messages
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_message_thread_integrity();

REVOKE ALL ON FUNCTION public.enforce_message_thread_integrity() FROM PUBLIC, anon, authenticated;
