-- Stage 1 prerequisite: canonical internal participant identity.
CREATE UNIQUE INDEX IF NOT EXISTS meeting_participants_meeting_staff_key
  ON public.meeting_participants(meeting_id, staff_id)
  WHERE staff_id IS NOT NULL;