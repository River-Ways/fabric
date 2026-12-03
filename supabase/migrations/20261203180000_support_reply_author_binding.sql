-- Bind support reply authors to the authenticated staff identity.
-- Direct browser INSERT is removed; the RPC derives identity from get_current_staff().
CREATE OR REPLACE FUNCTION public.support_case_reply(
  p_case_id uuid,
  p_content text,
  p_is_internal boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_case public.tickets;
  v_staff record;
  v_reply public.ticket_replies;
  v_content text := NULLIF(btrim(p_content), '');
  v_sender_name text;
BEGIN
  IF v_content IS NULL OR char_length(v_content) > 10000 THEN
    RAISE EXCEPTION 'Reply content must contain 1 to 10000 characters'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_case
  FROM public.tickets
  WHERE id = p_case_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Case not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_case.business_id
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not a member of this case''s business'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(NULLIF(btrim(s.full_name), ''),
                  NULLIF(btrim(s.name), ''),
                  'Support')
    INTO v_sender_name
  FROM public.staff s
  WHERE s.id = v_staff.id
    AND s.business_id = v_case.business_id;

  INSERT INTO public.ticket_replies (
    ticket_id, sender_type, sender_id, sender_name, content, is_internal
  )
  VALUES (
    v_case.id, 'staff', v_staff.id, v_sender_name, v_content,
    COALESCE(p_is_internal, false)
  )
  RETURNING * INTO v_reply;

  RETURN jsonb_build_object(
    'id', v_reply.id,
    'ticket_id', v_reply.ticket_id,
    'sender_type', v_reply.sender_type,
    'sender_id', v_reply.sender_id,
    'sender_name', v_reply.sender_name,
    'content', v_reply.content,
    'is_internal', v_reply.is_internal,
    'created_at', v_reply.created_at
  );
END
$fn$;

REVOKE ALL ON FUNCTION public.support_case_reply(uuid, text, boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.support_case_reply(uuid, text, boolean)
  TO authenticated;

-- The browser must not be able to forge sender_id or sender_name.
REVOKE INSERT ON TABLE public.ticket_replies FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS "Replies create" ON public.ticket_replies;

COMMENT ON FUNCTION public.support_case_reply(uuid, text, boolean) IS
  'Creates a support reply using the authenticated staff identity; caller-supplied author fields are not accepted.';
