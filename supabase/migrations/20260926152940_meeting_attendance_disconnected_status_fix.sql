ALTER TABLE public.meeting_participants
  DROP CONSTRAINT IF EXISTS meeting_participants_status_check;

ALTER TABLE public.meeting_participants
  ADD CONSTRAINT meeting_participants_status_check
  CHECK (
    status = ANY (ARRAY[
      'invited','joined','left','disconnected','removed','declined','no_show'
    ])
  );