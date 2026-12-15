-- Idempotent conversion from an accessible channel message to a real task.
-- The task remains in the existing tasks lifecycle; conversion never completes it.

CREATE TABLE IF NOT EXISTS public.message_task_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  message_id uuid UNIQUE REFERENCES public.messages(id) ON DELETE SET NULL,
  task_id uuid NOT NULL UNIQUE REFERENCES public.tasks(id) ON DELETE CASCADE,
  created_by uuid NOT NULL REFERENCES public.staff(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.message_task_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.message_task_links FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_task_from_message(
  p_message_id uuid,
  p_business_id uuid,
  p_title text,
  p_description text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_staff_id uuid;
  v_staff_count integer;
  v_message_content text;
  v_task_id uuid;
  v_title text;
BEGIN
  IF auth.uid() IS NULL OR p_message_id IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated user, message and business are required'
      USING ERRCODE = '42501';
  END IF;

  v_title := left(nullif(trim(p_title), ''), 160);
  IF v_title IS NULL THEN
    RAISE EXCEPTION 'A non-empty task title is required'
      USING ERRCODE = '22023';
  END IF;

  SELECT count(*) INTO v_staff_count
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;
  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Selected business staff identity is missing or ambiguous'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = (SELECT auth.uid())
    AND s.business_id = p_business_id
    AND s.active IS NOT FALSE
    AND s.is_active IS NOT FALSE;

  -- Lock the source message so concurrent retries serialize before checking
  -- the unique link. The channel helper enforces public/member visibility.
  SELECT m.content INTO v_message_content
  FROM public.messages m
  JOIN public.channels c ON c.id = m.channel_id
  WHERE m.id = p_message_id
    AND c.business_id = p_business_id
    AND m.message_type <> 'system'
    AND public.can_access_channel(c.id)
  FOR UPDATE OF m;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Message is not accessible in the selected business'
      USING ERRCODE = '42501';
  END IF;

  SELECT l.task_id INTO v_task_id
  FROM public.message_task_links l
  WHERE l.message_id = p_message_id
    AND l.business_id = p_business_id;
  IF FOUND THEN
    RETURN v_task_id;
  END IF;

  INSERT INTO public.tasks (
    business_id, title, description, status, priority, created_by
  )
  VALUES (
    p_business_id,
    v_title,
    coalesce(nullif(trim(p_description), ''), v_message_content),
    'todo',
    'medium',
    v_staff_id
  )
  RETURNING id INTO v_task_id;

  INSERT INTO public.message_task_links (
    business_id, message_id, task_id, created_by
  )
  VALUES (p_business_id, p_message_id, v_task_id, v_staff_id);

  RETURN v_task_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_task_from_message(uuid, uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_task_from_message(uuid, uuid, text, text) TO authenticated;

DO $verify$
BEGIN
  -- RLS is enabled and no client privilege is granted; only the definer RPC
  -- may create/read the idempotency link.
  IF has_table_privilege('authenticated', 'public.message_task_links', 'SELECT')
     OR has_table_privilege('authenticated', 'public.message_task_links', 'INSERT') THEN
    RAISE EXCEPTION 'message_task_links is directly accessible to authenticated';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.create_task_from_message(uuid,uuid,text,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_task_from_message(uuid,uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'message-to-task RPC grants are incorrect';
  END IF;
END
$verify$;
