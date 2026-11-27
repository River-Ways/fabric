-- Participant and attendance evidence rows must be changed by lifecycle
-- SECURITY DEFINER RPCs, not by broad tenant-member RLS policies.
-- The historical policies only check business membership. They do not prove
-- that the caller is the host or the participant named by the row.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_participants FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_participant_events FROM PUBLIC, anon, authenticated;

-- Keep the existing tenant-scoped SELECT policies. Guest token reads continue
-- to use the existing meeting.guest_token policy.
GRANT SELECT ON TABLE public.meeting_participants TO authenticated, anon;
GRANT SELECT ON TABLE public.meeting_participant_events TO authenticated;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.meeting_participants', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'DELETE')
     OR has_table_privilege('anon', 'public.meeting_participants', 'INSERT')
     OR has_table_privilege('anon', 'public.meeting_participants', 'UPDATE')
     OR has_table_privilege('anon', 'public.meeting_participants', 'DELETE') THEN
    RAISE EXCEPTION 'Browser roles retain direct write privileges on meeting participants';
  END IF;

  IF has_table_privilege('authenticated', 'public.meeting_participant_events', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'DELETE')
     OR has_table_privilege('anon', 'public.meeting_participant_events', 'INSERT')
     OR has_table_privilege('anon', 'public.meeting_participant_events', 'UPDATE')
     OR has_table_privilege('anon', 'public.meeting_participant_events', 'DELETE') THEN
    RAISE EXCEPTION 'Browser roles retain direct write privileges on meeting attendance evidence';
  END IF;
END
$verify$;

COMMENT ON TABLE public.meeting_participants IS
  'Meeting participant identity and attendance. Browser roles are read-only; lifecycle RPCs control writes.';
COMMENT ON TABLE public.meeting_participant_events IS
  'Append-only meeting attendance evidence. Browser roles are read-only; authorized lifecycle RPCs append events.';
