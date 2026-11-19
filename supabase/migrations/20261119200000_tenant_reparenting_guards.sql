-- Tenant-owned records cannot be reassigned to another business/parent after creation.
-- A dedicated transfer workflow must be used if cross-business movement is ever required.

CREATE OR REPLACE FUNCTION public.prevent_tenant_scope_reparenting()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF to_jsonb(NEW) -> TG_ARGV[0] IS DISTINCT FROM to_jsonb(OLD) -> TG_ARGV[0] THEN
    RAISE EXCEPTION 'tenant scope reparenting is not permitted for %.%', TG_TABLE_NAME, TG_ARGV[0]
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.prevent_tenant_scope_reparenting() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS prevent_departments_business_reparenting ON public.departments;
CREATE TRIGGER prevent_departments_business_reparenting
  BEFORE UPDATE ON public.departments
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_teams_business_reparenting ON public.teams;
CREATE TRIGGER prevent_teams_business_reparenting
  BEFORE UPDATE ON public.teams
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_meetings_business_reparenting ON public.meetings;
CREATE TRIGGER prevent_meetings_business_reparenting
  BEFORE UPDATE ON public.meetings
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_events_business_reparenting ON public.events;
CREATE TRIGGER prevent_events_business_reparenting
  BEFORE UPDATE ON public.events
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_staff_assignments_business_reparenting ON public.staff_assignments;
CREATE TRIGGER prevent_staff_assignments_business_reparenting
  BEFORE UPDATE ON public.staff_assignments
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_meeting_participants_reparenting ON public.meeting_participants;
CREATE TRIGGER prevent_meeting_participants_reparenting
  BEFORE UPDATE ON public.meeting_participants
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('meeting_id');

DROP TRIGGER IF EXISTS prevent_event_participants_reparenting ON public.event_participants;
CREATE TRIGGER prevent_event_participants_reparenting
  BEFORE UPDATE ON public.event_participants
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('event_id');

DROP TRIGGER IF EXISTS prevent_meeting_media_reparenting ON public.meeting_media;
CREATE TRIGGER prevent_meeting_media_reparenting
  BEFORE UPDATE ON public.meeting_media
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('meeting_id');

DROP TRIGGER IF EXISTS prevent_meeting_captures_business_reparenting ON public.meeting_captures;
CREATE TRIGGER prevent_meeting_captures_business_reparenting
  BEFORE UPDATE ON public.meeting_captures
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('business_id');

DROP TRIGGER IF EXISTS prevent_meeting_captures_meeting_reparenting ON public.meeting_captures;
CREATE TRIGGER prevent_meeting_captures_meeting_reparenting
  BEFORE UPDATE ON public.meeting_captures
  FOR EACH ROW EXECUTE FUNCTION public.prevent_tenant_scope_reparenting('meeting_id');
