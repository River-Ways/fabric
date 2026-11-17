-- Make Live Chat management authorization resolve the conversation's
-- business explicitly instead of choosing an arbitrary row from get_current_staff().
-- Also preserve legacy staff rows whose activity flags are NULL.

DROP POLICY IF EXISTS chat_conversations_update_manager ON public.chat_conversations;
CREATE POLICY chat_conversations_update_manager
ON public.chat_conversations
FOR UPDATE TO authenticated
USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']))
WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));

CREATE OR REPLACE FUNCTION public.mark_chat_conversation_read(p_conversation_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id
  FROM public.chat_conversations
  WHERE id = p_conversation_id;

  IF v_business_id IS NULL THEN RETURN false; END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.user_id = (SELECT auth.uid())
      AND s.business_id = v_business_id
      AND s.active IS NOT FALSE
      AND s.is_active IS NOT FALSE
  ) THEN
    RETURN false;
  END IF;

  UPDATE public.chat_conversations
  SET unread_count = 0
  WHERE id = p_conversation_id
    AND business_id = v_business_id;

  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_chat_conversation_read(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_chat_conversation_read(uuid) TO authenticated;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'chat_conversations'
      AND policyname = 'chat_conversations_update_manager'
      AND cmd = 'UPDATE'
      AND qual LIKE '%has_business_role%'
      AND with_check LIKE '%has_business_role%'
  ) THEN
    RAISE EXCEPTION 'Live Chat update policy is not explicitly business-scoped';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.mark_chat_conversation_read(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.mark_chat_conversation_read(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Live Chat read-state RPC grants are incorrect';
  END IF;
END
$verify$;
