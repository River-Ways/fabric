-- Extend meeting reads and collaboration to organization-level accessible businesses.
-- Existing direct-staff policies remain in place; these additive policies use the
-- canonical membership helper so group owners/admins can work in subsidiaries
-- without inventing a staff identity in every subsidiary.

-- Meeting rows: group admins may read and update accessible subsidiary meetings.
-- Creation still requires a real staff identity through meetings_insert_member.
DROP POLICY IF EXISTS meetings_select_accessible_business ON public.meetings;
CREATE POLICY meetings_select_accessible_business ON public.meetings
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));

DROP POLICY IF EXISTS meetings_update_accessible_business ON public.meetings;
CREATE POLICY meetings_update_accessible_business ON public.meetings
  FOR UPDATE TO authenticated
  USING (public.is_business_member(business_id))
  WITH CHECK (public.is_business_member(business_id));

-- Capture metadata is readable within the selected accessible business.
DROP POLICY IF EXISTS meeting_captures_select_accessible_business ON public.meeting_captures;
CREATE POLICY meeting_captures_select_accessible_business ON public.meeting_captures
  FOR SELECT TO authenticated
  USING (
    public.is_business_member(business_id)
    AND (meeting_id IS NULL OR EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_captures.meeting_id
        AND m.business_id = meeting_captures.business_id
    ))
  );

-- Recording metadata follows the meeting's business scope.
DROP POLICY IF EXISTS meeting_media_select_accessible_business ON public.meeting_media;
CREATE POLICY meeting_media_select_accessible_business ON public.meeting_media
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_media.meeting_id
      AND public.is_business_member(m.business_id)
  ));

-- Group admins can inspect and manage internal meeting participants.
DROP POLICY IF EXISTS meeting_participants_select_accessible_business ON public.meeting_participants;
CREATE POLICY meeting_participants_select_accessible_business ON public.meeting_participants
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ));

DROP POLICY IF EXISTS meeting_participants_insert_accessible_business ON public.meeting_participants;
CREATE POLICY meeting_participants_insert_accessible_business ON public.meeting_participants
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ));

DROP POLICY IF EXISTS meeting_participants_update_accessible_business ON public.meeting_participants;
CREATE POLICY meeting_participants_update_accessible_business ON public.meeting_participants
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ));

DROP POLICY IF EXISTS meeting_participants_delete_accessible_business ON public.meeting_participants;
CREATE POLICY meeting_participants_delete_accessible_business ON public.meeting_participants
  FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ));

-- Attendance evidence remains append-only; accessible business members may read
-- the timeline and append participant events, but no UPDATE/DELETE policy is added.
DROP POLICY IF EXISTS meeting_participant_events_select_accessible_business ON public.meeting_participant_events;
CREATE POLICY meeting_participant_events_select_accessible_business ON public.meeting_participant_events
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participant_events.meeting_id
      AND public.is_business_member(m.business_id)
  ));

DROP POLICY IF EXISTS meeting_participant_events_insert_accessible_business ON public.meeting_participant_events;
CREATE POLICY meeting_participant_events_insert_accessible_business ON public.meeting_participant_events
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participant_events.meeting_id
      AND public.is_business_member(m.business_id)
  ));

-- Meeting chat is readable to accessible business members. Sending still
-- requires an actual staff identity or a valid guest token through existing rules.
DROP POLICY IF EXISTS meeting_chat_select_accessible_business ON public.meeting_chat_messages;
CREATE POLICY meeting_chat_select_accessible_business ON public.meeting_chat_messages
  FOR SELECT TO authenticated
  USING (public.is_business_member(business_id));


-- Restrictive tenant-binding checks protect all permissive participant policies,
-- including the pre-existing direct-staff policies.
DROP POLICY IF EXISTS meeting_participants_tenant_binding_insert ON public.meeting_participants;
CREATE POLICY meeting_participants_tenant_binding_insert ON public.meeting_participants
  AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_participants.meeting_id
        AND public.is_business_member(m.business_id)
        AND (
          meeting_participants.staff_id IS NULL
          OR EXISTS (
            SELECT 1 FROM public.staff s
            WHERE s.id = meeting_participants.staff_id
              AND s.business_id = m.business_id
          )
        )
    )
  );

DROP POLICY IF EXISTS meeting_participants_tenant_binding_update ON public.meeting_participants;
CREATE POLICY meeting_participants_tenant_binding_update ON public.meeting_participants
  AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND public.is_business_member(m.business_id)
      AND (
        meeting_participants.staff_id IS NULL
        OR EXISTS (
          SELECT 1 FROM public.staff s
          WHERE s.id = meeting_participants.staff_id
            AND s.business_id = m.business_id
        )
      )
  ));

DROP POLICY IF EXISTS meeting_participant_events_tenant_binding_insert ON public.meeting_participant_events;
CREATE POLICY meeting_participant_events_tenant_binding_insert ON public.meeting_participant_events
  AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.meetings m
      JOIN public.meeting_participants p
        ON p.id = meeting_participant_events.participant_id
       AND p.meeting_id = meeting_participant_events.meeting_id
      WHERE m.id = meeting_participant_events.meeting_id
        AND public.is_business_member(m.business_id)
    )
  );


-- Meeting host identity must always belong to the same business as the meeting.
-- This is restrictive so it ANDs with both the legacy staff policies and the
-- new accessible-business group policies.
DROP POLICY IF EXISTS meetings_tenant_binding_insert ON public.meetings;
CREATE POLICY meetings_tenant_binding_insert ON public.meetings
  AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    public.is_business_member(meetings.business_id)
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = meetings.staff_id
        AND s.business_id = meetings.business_id
    )
  );

DROP POLICY IF EXISTS meetings_tenant_binding_update ON public.meetings;
CREATE POLICY meetings_tenant_binding_update ON public.meetings
  AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (public.is_business_member(business_id))
  WITH CHECK (
    public.is_business_member(business_id)
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = meetings.staff_id
        AND s.business_id = meetings.business_id
    )
  );
