-- Extend calendar event and attendee reads/updates to organization-scope admins.
-- Event creation remains tied to a real staff organizer in the selected business.

DROP POLICY IF EXISTS events_select_group_scope ON public.events;
CREATE POLICY events_select_group_scope ON public.events
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = events.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ));

DROP POLICY IF EXISTS events_update_group_scope ON public.events;
CREATE POLICY events_update_group_scope ON public.events
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = events.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses() ab
    WHERE ab.business_id = events.business_id
      AND ab.access_reason = 'organization_scope'
      AND ab.access_role IN ('group_owner', 'group_admin')
  ));

DROP POLICY IF EXISTS event_participants_select_group_scope ON public.event_participants;
CREATE POLICY event_participants_select_group_scope ON public.event_participants
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.events e
    JOIN public.get_current_accessible_businesses() ab
      ON ab.business_id = e.business_id
     AND ab.access_reason = 'organization_scope'
     AND ab.access_role IN ('group_owner', 'group_admin')
    WHERE e.id = event_participants.event_id
  ));

DROP POLICY IF EXISTS event_participants_insert_group_scope ON public.event_participants;
CREATE POLICY event_participants_insert_group_scope ON public.event_participants
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.events e
    JOIN public.get_current_accessible_businesses() ab
      ON ab.business_id = e.business_id
     AND ab.access_reason = 'organization_scope'
     AND ab.access_role IN ('group_owner', 'group_admin')
    WHERE e.id = event_participants.event_id
  ));

-- Restrictive tenant binding applies to existing staff policies and group policies.
DROP POLICY IF EXISTS events_tenant_binding_insert ON public.events;
CREATE POLICY events_tenant_binding_insert ON public.events
  AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    public.is_business_member(business_id)
    AND (
      organizer_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.staff s
        WHERE s.id = events.organizer_id
          AND s.business_id = events.business_id
      )
    )
  );

DROP POLICY IF EXISTS events_tenant_binding_update ON public.events;
CREATE POLICY events_tenant_binding_update ON public.events
  AS RESTRICTIVE FOR UPDATE TO authenticated
  USING (public.is_business_member(business_id))
  WITH CHECK (
    public.is_business_member(business_id)
    AND (
      organizer_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.staff s
        WHERE s.id = events.organizer_id
          AND s.business_id = events.business_id
      )
    )
  );

DROP POLICY IF EXISTS event_participants_tenant_binding_insert ON public.event_participants;
CREATE POLICY event_participants_tenant_binding_insert ON public.event_participants
  AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.events e
      WHERE e.id = event_participants.event_id
        AND public.is_business_member(e.business_id)
        AND (
          event_participants.staff_id IS NULL
          OR EXISTS (
            SELECT 1 FROM public.staff s
            WHERE s.id = event_participants.staff_id
              AND s.business_id = e.business_id
          )
        )
    )
  );
