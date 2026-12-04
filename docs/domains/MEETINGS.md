# DOMAIN: MEETINGS

> **Target architecture + verified gap list:** see
> `docs/architecture/AVENIZE_MEETING_SYSTEM_ARCHITECTURE.md` (v1.0, 2026-08-24). As of
> origin/main `27fb2ac` the Meetings journey is **INCOMPLETE** (Excellence Constitution,
> Article I): the native WebRTC room and capture tray are real, but the live pages bypass the
> lifecycle RPCs (G1), there is no native meeting chat (G2), no post-meeting record (G3),
> captures are untyped (G4), the transcription executor is absent (G5), business integration
> is unwired (G6), meeting history is partial (G7), media robustness is undesigned (G8), and
> the 20260822140000 migration-number collision was since resolved (G9 closed by commit
> d234222, renumbered to 20260822141000). Closure plan: M1–M6 in the target architecture. The specification below describes the domain contract to reach.

**Purpose:** a complete meeting product — schedule, lobby, video/audio, participants,
chat, agenda, capture, transcript, decisions, actions, report, analytics — as ONE
domain. Capture belongs naturally inside it (see CAPTURE.md), never a detached app.

**Responsibilities:** lifecycle (create/start/join/leave/end), participant evidence,
external guests (token), recording (private bucket + signed URLs), async captures,
transcription + summary + decisions/actions extraction, post-meeting report,
cross-meeting analytics.

**Entities:** meetings, meeting_participants (staff_id OR guest_token),
meeting_participant_events (append-only evidence), meeting_media, meeting_captures,
meeting_transcripts + transcript_segments (GIN FTS), meeting_summaries,
meeting_decisions (4-status), meeting_actions (5-status → real tasks),
meeting_reports (immutable snapshots).

**States:** meeting scheduled → in_progress → completed/cancelled; participant
invited → joined → left; recording pending → available/failed → expired; decision
proposed → decided → reversed/superseded (reversed stays visible — audit).

**User flows:** create → invite (internal or guest token link) → join lobby →
Jitsi video room → record → transcribe → intelligence view (summary/decisions/
actions/transcript search) → generate report (notifies attendees) → analytics.

**Permissions:** all lifecycle RPCs membership-guarded; guest join via generated
token (single-purpose); signed-URL generation verifies membership server-side.

**Database:** 20260818400000 (Phase A lifecycle), 18500000 (recording/capture),
18600000 (transcript/decisions/actions), 18700000 (reports), 18800000 (analytics),
20260822140000 governance meeting scheduling (board meetings reuse this lifecycle —
no parallel meeting system).

**APIs:** create_meeting, start_meeting, join_meeting, leave_meeting, end_meeting,
generate_meeting_token, create_recording_upload_path, finalize_recording,
generate_recording_signed_url, save_transcript, save_meeting_decisions,
create_action_task, get_meeting_intelligence, search_transcripts,
generate_meeting_report, meeting_analytics.

**Events:** lifecycle RPCs emit business_events; meetings.scheduled platform event.

**Notifications:** attendee notifications on explicit report generation only
(anti-spam — not on every transcript refresh).

**Analytics:** meeting_analytics (totals, completion % — NULL when no actions,
wasted-meeting detection, per-staff load; small-sample caution < 5 meetings).

**AI interaction:** Whisper transcription + GPT extraction (decisions/actions) with
the null-don't-fabricate contract; extraction failure is non-fatal.

**Failure states:** recording upload fails → honest failed status + retry; transcript
unavailable → honest "not available"; Jitsi blocked → lobby/chat still work.

**Recovery:** expire_recordings retention sweeper; failed captures keep blobs for
single-click retry.

**Security:** recordings bucket PRIVATE; never getPublicUrl; board visibility
boundary respected in scheduling.

**Accessibility:** lobby controls labeled; chat keyboard-operable; captions via
transcript.

**Performance:** intelligence view is ONE get_meeting_intelligence call; analytics
aggregate server-side.

**Tests:** meetingLifecycle (18), meetingRecordingCapture (14),
meetingTranscriptDecisions (16), meetingReport (13), meetingAnalytics (14).

**Definition of Done:** the full create→join→capture→process→actions chain works
with evidence, and a meeting outcome becomes a tracked task + claim (outcome loop).


## Workspace & document intelligence update (2026-12-04)

The older architecture notes above are a historical gap snapshot and must not be treated as
current end-to-end certification. The current repository contains a
`supabase/functions/transcribe-meeting/index.ts` executor and a corresponding static security
audit (`scripts/security/audit-meeting-transcription.mjs`). Their presence proves code exists,
not that recording → transcription → summary → report works in a real tenant. Re-run the
security audit and verify the entire lifecycle on the exact candidate commit.

### Shared documents in meetings

- Add a Documents panel to the existing meeting workspace; do not create a separate meeting
  product or copy source files into a second bucket.
- Select an existing canonical `documents` record or upload through the Files domain.
- Link the document to the meeting through an additive, tenant-bound relationship after
  schema/RLS review. The relationship must record who shared it, when, the access mode, and
  revocation/expiry state.
- Presentation mode is host-controlled and read-only for attendees. Collaboration mode allows
  only explicitly authorised comment/edit operations.
- External guests see only documents explicitly shared with that meeting. They must never gain
  general business-library access.
- The meeting record retains document references and sharing activity; ending the meeting does
  not delete the original document.

### AI document interpretation during meetings

- AI may summarise the whole document or selected page/section, explain a passage, extract
  supported fields, compare documents, and identify questions or inconsistencies.
- Answers must reference page/section/source evidence where available, distinguish document
  facts from interpretation, and abstain when evidence is insufficient.
- The AI request must re-check the current user's permission to the source document and the
  meeting share. A previously minted signed URL or cached embedding is not proof of current
  authorization.
- AI-generated decisions, action items, edits, and CRM/finance updates remain proposals until
  a human reviews and confirms them.
- Meeting recordings and transcripts require clear participant notice/consent, retention
  controls, and tenant-bound access.

The authoritative delivery sequence, candidate technology review, proposed relationship
schema, threat boundaries, and acceptance criteria are in
`docs/architecture/AVENIZE_WORKSPACE_DOCUMENT_INTELLIGENCE.md`.
