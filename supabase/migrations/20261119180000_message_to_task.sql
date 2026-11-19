-- Convert an authorised channel message into one canonical Avenize task.
-- The source_message_id key makes retries idempotent. The task remains in the
-- existing tasks table and follows the task module's own lifecycle and RLS.
ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS source_message_id uuid
  REFERENCES public.messages(id) ON DELETE SET NULL;

CREATE UNIQUE INDEX IF NOT EXISTS tasks_source_message_id_unique
  ON public.tasks(source_message_id)
  WHERE source_message_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.create_task_from_message(p_message_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_me public.staff%ROWTYPE;
  v_message record;
  v_existing_task_id uuid;
  v_task_id uuid;
  v_title text;
BEGIN
  IF p_message_id IS NULL THEN
    RAISE EXCEPTION 'A source message is required.'
      USING ERRCODE = '22023';
  END IF;

  SELECT *
    INTO v_me
    FROM public.staff
   WHERE user_id = (SELECT auth.uid())
     AND is_active = true
   LIMIT 1;

  IF v_me.id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required.'
      USING ERRCODE = '42501';
  END IF;

  -- Serialize retries for one source message. The unique index is the final
  -- integrity guard if a caller bypasses this function.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_message_id::text, 0));

  SELECT m.id, m.channel_id, m.content, c.business_id, c.name AS channel_name
    INTO v_message
    FROM public.messages AS m
    JOIN public.channels AS c ON c.id = m.channel_id
   WHERE m.id = p_message_id
     AND c.business_id = v_me.business_id
     AND public.can_access_channel(c.id);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The source message is not available to this user.'
      USING ERRCODE = '42501';
  END IF;

  SELECT t.id
    INTO v_existing_task_id
    FROM public.tasks AS t
   WHERE t.business_id = v_me.business_id
     AND t.source_message_id = p_message_id
   LIMIT 1;

  IF v_existing_task_id IS NOT NULL THEN
    RETURN v_existing_task_id;
  END IF;

  v_title := left(
    regexp_replace(btrim(COALESCE(v_message.content, '')), E'\\s+', ' ', 'g'),
    120
  );
  IF v_title = '' THEN
    v_title := left('Follow up from #' || v_message.channel_name, 120);
  END IF;

  INSERT INTO public.tasks (
    business_id, title, description, status, priority, created_by, source_message_id
  )
  VALUES (
    v_me.business_id,
    v_title,
    left(
      'Created from a message in #' || v_message.channel_name ||
      chr(10) || 'Source message: ' || v_message.id::text ||
      chr(10) || chr(10) || COALESCE(v_message.content, ''),
      5000
    ),
    'todo',
    'medium',
    v_me.id,
    p_message_id
  )
  RETURNING id INTO v_task_id;

  RETURN v_task_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_task_from_message(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_task_from_message(uuid) TO authenticated;
