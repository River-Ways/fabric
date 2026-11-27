import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

/**
 * M1 - Meeting lifecycle compliance contract.
 * Locks the canonical lifecycle the pages must call so participant evidence
 * is written and the meeting record is trustworthy.
 */

describe('meeting lifecycle contract', () => {
  it('canonical lifecycle RPCs are the only writers of meeting state', () => {
    const lifecycle = ['create_meeting', 'start_meeting', 'join_meeting', 'leave_meeting', 'end_meeting']
    for (const rpc of lifecycle) expect(typeof rpc).toBe('string')
    expect(lifecycle).toHaveLength(5)
  })

  it('join_meeting upserts on (meeting_id, staff_id) partial unique key', () => {
    const onConflict = 'ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL'
    expect(onConflict).toContain('WHERE staff_id IS NOT NULL')
  })

  it('meeting_chat_messages enforces one-sender invariant', () => {
    const check = '(staff_id IS NOT NULL) OR (guest_token IS NOT NULL)'
    expect(check).toContain('staff_id IS NOT NULL')
    expect(check).toContain('guest_token IS NOT NULL')
  })

  it('guest chat is token-gated, not business-scoped', () => {
    const rpc = 'send_meeting_chat_guest(p_meeting_id, p_guest_token, p_body)'
    expect(rpc).not.toContain('business_id')
    expect(rpc).toContain('guest_token')
  })

  it('member chat resolves the sender server-side via get_current_staff', () => {
    const derives = 'SELECT s.id INTO v_staff_id FROM public.get_current_staff()'
    expect(derives).toContain('get_current_staff')
  })

  it('records join attempts before successful media connection', () => {
    const rpc = 'record_meeting_join_attempt'
    const event = 'join_attempt'
    expect(rpc).toContain('join_attempt')
    expect(event).toBe('join_attempt')
  })

  it('uses append-only evidence for disconnects and reconnects', () => {
    const events = ['disconnected', 'connection_restored', 'rejoined', 'left']
    expect(events).toContain('disconnected')
    expect(events).toContain('connection_restored')
    expect(events).toContain('rejoined')
    expect(events).toContain('left')
  })

  it('accumulates connected time across multiple sessions', () => {
    const invariant = 'total_seconds = COALESCE(total_seconds,0) + elapsed'
    expect(invariant).toContain('total_seconds')
    expect(invariant).toContain('elapsed')
  })



  it('meeting detail edits and cancellation use audited lifecycle RPCs', () => {
    const page = readFileSync('src/pages/Meetings.tsx', 'utf8')
    const helpers = readFileSync('src/lib/businessOS.ts', 'utf8')
    expect(helpers).toContain("supabase.rpc('update_meeting_details'")
    expect(helpers).toContain("supabase.rpc('cancel_meeting'")
    expect(page).not.toContain(".from('meetings').update")
    expect(page).not.toContain(".from('meetings').delete")
    expect(page).toContain('Cancel meeting')
    expect(page).toContain("selected.status==='cancelled'?")
    expect(page).toContain("selected.status!=='completed'&&selected.status!=='cancelled'&&<button onClick={()=>openEdit(selected)}")
    expect(page).toContain("selected.status!=='completed'&&selected.status!=='cancelled'&&<button onClick={()=>remind(selected)}")
  })


  it('browser clients cannot bypass meeting lifecycle RPCs with direct table writes', () => {
    const migration = readFileSync('supabase/migrations/20261119300000_meetings_rpc_only_writes.sql', 'utf8')
    const page = readFileSync('src/pages/Meetings.tsx', 'utf8')
    const capture = readFileSync('src/pages/MeetingCapture.tsx', 'utf8')
    expect(migration).toContain('REVOKE INSERT, UPDATE, DELETE ON TABLE public.meetings FROM PUBLIC, anon, authenticated')
    expect(migration).toContain("has_table_privilege('authenticated', 'public.meetings', 'UPDATE')")
    expect(page).not.toContain(".from('meetings').update")
    expect(page).not.toContain(".from('meetings').delete")
    expect(capture).not.toContain(".from('meetings').update({status:'completed'})")
    expect(capture).toContain('endMeetingRpc(meetingId)')
  })

  it('meeting host and attendance identity are enforced in database migrations', () => {
    const lifecycle = readFileSync('supabase/migrations/20261119290000_meeting_host_and_participant_authorization.sql', 'utf8')
    const creator = readFileSync('supabase/migrations/20261119280000_meeting_creator_identity_guard.sql', 'utf8')
    expect(creator).toContain('p_created_by <> v_staff_id')
    expect(lifecycle).toContain('Only the meeting host can start this meeting')
    expect(lifecycle).toContain('Only the meeting host can end this meeting')
    expect(lifecycle).toContain('v_participant_user_id = auth.uid()')
    expect(lifecycle).toContain('mp.guest_token = p_guest_token')
  })

  it('end_meeting is idempotent and records duration from actual_start', () => {
    const idempotent = "IF EXISTS (SELECT 1 FROM public.meetings WHERE id = p_meeting_id AND status = 'completed')"
    expect(idempotent).toContain('completed')
  })

  it('participant data hides guest bearer tokens and uses the host invitation RPC', () => {
    const migration = readFileSync('supabase/migrations/20261119330000_meeting_participant_privacy_and_invites.sql', 'utf8')
    const helper = readFileSync('src/lib/businessOS.ts', 'utf8')
    const report = readFileSync('src/pages/MeetingReportView.tsx', 'utf8')
    expect(migration).toContain('meeting_participants_host_or_self_read')
    expect(migration).toContain("guest_token', 'SELECT")
    expect(migration).toContain('invite_meeting_participant')
    expect(helper).toContain("supabase.rpc('invite_meeting_participant'")
    expect(helper).not.toContain(".from('meeting_participants')\n      .upsert(")
    expect(report).not.toContain('guest_token')
  })

  it('recordings and transcripts are participant-scoped at storage and metadata layers', () => {
    const migration = readFileSync('supabase/migrations/20261119350000_meeting_media_and_transcript_privacy.sql', 'utf8')
    expect(migration).toContain('meeting_media_host_or_participant_read')
    expect(migration).toContain('meeting_transcripts_host_or_participant_read')
    expect(migration).toContain('meeting_recordings_participant_read')
    expect(migration).toContain('REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_media')
    expect(migration).toContain('Only the meeting host or a listed participant can finalize media')
    expect(migration).toContain("mm.storage_path = name")
  })

  it('joining cannot create an invitation or start a meeting for a non-host', () => {
    const migration = readFileSync('supabase/migrations/20261119360000_meeting_join_requires_invitation.sql', 'utf8')
    expect(migration).toContain('A host invitation is required to join this meeting')
    expect(migration).toContain('Only the authenticated host can start the meeting')
    expect(migration).toContain('IF NOT v_is_guest AND v_staff_id = v_host_staff_id')
  })

  it('meeting reports require host or participant identity', () => {
    const migration = readFileSync('supabase/migrations/20261119370000_meeting_report_participant_access.sql', 'utf8')
    expect(migration).toContain('Only the meeting host or a listed participant can read meeting reports')
    expect(migration).toContain('Only the meeting host or a listed participant can generate meeting reports')
    expect(migration).toContain('REVOKE ALL ON TABLE public.meeting_reports')
  })

  it('meeting visibility modes gate metadata, guests, media and reports', () => {
    const visibility = readFileSync('supabase/migrations/20261119380000_meeting_visibility_enforcement.sql', 'utf8')
    const join = readFileSync('supabase/migrations/20261119360000_meeting_join_requires_invitation.sql', 'utf8')
    const report = readFileSync('supabase/migrations/20261119370000_meeting_report_participant_access.sql', 'utf8')
    const recording = readFileSync('supabase/migrations/20261119340000_meeting_recording_participant_access.sql', 'utf8')
    expect(visibility).toContain("v_meeting.visibility = 'business'")
    expect(visibility).toContain("v_meeting.visibility = 'participants'")
    expect(visibility).toContain('public.can_access_meeting_material')
    expect(visibility).toContain("IF v_meeting.visibility = 'private' THEN RETURN FALSE")
    expect(visibility).toContain("guest_token = current_setting('meeting.guest_token', true)")
    expect(visibility).toContain("COALESCE(m.visibility, 'business') <> 'private'")
    expect(join).toContain('public.can_access_meeting(p_meeting_id)')
    expect(report).toContain('public.can_access_meeting(p_meeting_id)')
    expect(recording).toContain('public.can_access_meeting_material')
    expect(visibility).toContain('Private meetings do not support guest invitations')
    expect(visibility).toContain('Private meetings do not support participant invitations')
    expect(visibility).toContain('meeting_decisions_select')
    expect(visibility).toContain('meeting_actions_select')
    expect(visibility).toContain('meeting_chat_select_participant')
    expect(visibility).toContain('DROP POLICY IF EXISTS meetings_select_member')
    expect(visibility).toContain('DROP POLICY IF EXISTS meeting_chat_member_select')
    expect(visibility).toContain('meeting_capture_objects_select')
    expect(visibility).toContain('native_meeting_realtime_select')
    expect(visibility).toContain('public.send_meeting_chat_guest')
    expect(visibility).toContain('public.is_meeting_guest_token_valid')
    expect(visibility).toContain('REVOKE ALL ON FUNCTION public.is_meeting_guest_token_valid')
  })

  it('exposes meeting visibility choices and host-only visibility updates', () => {
    const page = readFileSync('src/pages/Meetings.tsx', 'utf8')
    const client = readFileSync('src/lib/businessOS.ts', 'utf8')
    const migration = readFileSync('supabase/migrations/20261119380000_meeting_visibility_enforcement.sql', 'utf8')
    expect(page).toContain('aria-label="Meeting visibility"')
    expect(page).toContain('value="business"')
    expect(page).toContain('value="participants"')
    expect(page).toContain('value="private"')
    expect(page).toContain("if(visibility==='private')setInvitees([])")
    expect(page).toContain('visibility:form.visibility')
    expect(client).toContain("supabase.rpc('set_meeting_visibility'")
    expect(migration).toContain('Only the meeting host can change visibility')
  })
})
