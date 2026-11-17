-- Reconcile the complete internal attendee roster and its append-only evidence.
CREATE OR REPLACE FUNCTION public.sync_meeting_participants(
  p_meeting_id UUID,
  p_staff_ids UUID[]
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_actor_staff_id UUID;
  v_actor_role TEXT;
  v_target_ids UUID[] := COALESCE(p_staff_ids, ARRAY[]::UUID[]);
  v_added UUID[] := ARRAY[]::UUID[];
  v_removed UUID[] := ARRAY[]::UUID[];
  v_existing RECORD;
  v_participant_id UUID;
  v_target_staff_id UUID;
  v_existing_status TEXT;
BEGIN
  IF cardinality(v_target_ids) <> (SELECT count(DISTINCT id) FROM unnest(v_target_ids) AS ids(id)) THEN
    RAISE EXCEPTION 'Duplicate meeting participants are not allowed';
  END IF;

  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
    FROM public.meetings m
   WHERE m.id = p_meeting_id
   FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found';
  END IF;

  SELECT cs.id, cs.role
    INTO v_actor_staff_id, v_actor_role
    FROM public.get_current_staff() cs
   WHERE cs.business_id = v_business_id
   LIMIT 1;

  IF v_actor_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager')
     AND v_host_staff_id IS DISTINCT FROM v_actor_staff_id
     AND NOT EXISTS (
       SELECT 1 FROM public.meetings m
        WHERE m.id = p_meeting_id AND m.created_by = v_actor_staff_id
     ) THEN
    RAISE EXCEPTION 'Not authorized to manage meeting participants' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM unnest(v_target_ids) AS requested(staff_id)
      LEFT JOIN public.staff s
        ON s.id = requested.staff_id AND s.business_id = v_business_id
     WHERE s.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Every participant must belong to the meeting business' USING ERRCODE = '42501';
  END IF;

  FOR v_existing IN
    SELECT mp.id, mp.staff_id, mp.status
      FROM public.meeting_participants mp
     WHERE mp.meeting_id = p_meeting_id
       AND mp.staff_id IS NOT NULL
       AND mp.status <> 'removed'
       AND NOT (mp.staff_id = ANY(v_target_ids))
     FOR UPDATE
  LOOP
    UPDATE public.meeting_participants
       SET status = 'removed', left_at = NOW(), updated_at = NOW()
     WHERE id = v_existing.id;

    INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type, metadata)
    VALUES (p_meeting_id, v_existing.id, 'removed',
            jsonb_build_object('source', 'meeting_editor', 'staff_id', v_existing.staff_id));

    v_removed := array_append(v_removed, v_existing.staff_id);
  END LOOP;

  FOR v_target_staff_id IN
    SELECT requested.staff_id
      FROM unnest(v_target_ids) AS requested(staff_id)
  LOOP
    v_participant_id := NULL;
    v_existing_status := NULL;
    SELECT mp.id, mp.status
      INTO v_participant_id, v_existing_status
      FROM public.meeting_participants mp
     WHERE mp.meeting_id = p_meeting_id
       AND mp.staff_id = v_target_staff_id
     FOR UPDATE;

    IF v_participant_id IS NULL THEN
      INSERT INTO public.meeting_participants (meeting_id, staff_id, role, status, invited_at)
      VALUES (p_meeting_id, v_target_staff_id, 'participant', 'invited', NOW())
      RETURNING id INTO v_participant_id;

      INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type, metadata)
      VALUES (p_meeting_id, v_participant_id, 'invited',
              jsonb_build_object('source', 'meeting_editor'));
      v_added := array_append(v_added, v_target_staff_id);
    ELSIF v_existing_status NOT IN ('invited', 'joined') THEN
      UPDATE public.meeting_participants
         SET status = 'invited', invited_at = NOW(), left_at = NULL, updated_at = NOW()
       WHERE id = v_participant_id;

      INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type, metadata)
      VALUES (p_meeting_id, v_participant_id, 'invited',
              jsonb_build_object('source', 'meeting_editor', 'reinvited', true));
      v_added := array_append(v_added, v_target_staff_id);
    END IF;
  END LOOP;

  RETURN jsonb_build_object('added_staff_ids', to_jsonb(v_added), 'removed_staff_ids', to_jsonb(v_removed));
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_meeting_participants(UUID, UUID[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_meeting_participants(UUID, UUID[]) TO authenticated, service_role;
