ALTER TABLE public.meeting_participant_events
  DROP CONSTRAINT IF EXISTS meeting_participant_events_event_type_check;

ALTER TABLE public.meeting_participant_events
  ADD CONSTRAINT meeting_participant_events_event_type_check
  CHECK (
    event_type = ANY (ARRAY[
      'invited','join_attempt','joined','left','rejoined','disconnected',
      'connection_restored','removed','muted','unmuted','camera_on','camera_off',
      'screen_share_started','screen_share_stopped','hand_raised','hand_lowered'
    ])
  );