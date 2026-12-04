# Avenize Workspace & Document Intelligence

**Status:** Implementation contract and phased delivery plan  
**Owner:** Product / Engineering  
**Scope:** Files, document preview, secure sharing, meeting document collaboration, AI document interpretation, and meeting intelligence  
**Architecture rule:** Avenize owns identity, tenancy, permissions, metadata, business relationships, audit, and user experience. Specialist libraries provide bounded capabilities; they do not become a second application or identity system.

## 1. Product outcome

A business user can store and find a document, open it inside Avenize, share it with authorised people, review it during an Avenize meeting, ask AI questions about it, and turn reviewed outcomes into approved business actions without losing the source document or its access controls.

The meeting record remains the canonical object for the meeting. The document remains the canonical object for the file. A meeting-document relationship links them; it does not copy the file or create a second document store.

## 2. Current repository baseline (verified from main at ee853666ec98fde08273db0f83dad35f6829b227)

### Files and documents already present
- `src/pages/DocumentsHub.tsx` provides a business-scoped library, folders, upload, rename, star, delete, download, and private-bucket signed URLs.
- The Documents Hub currently opens files in a new browser tab rather than an in-app preview. The first implementation in this workstream replaces that behaviour with an in-app PDF/image preview and an explicit download fallback for unsupported formats.
- The existing `documents` and `document_folders` tables and private `documents` storage bucket are the starting point. Do not create a second file library.
- The file domain contract already requires private storage, server-side validation, membership-checked access, short-lived signed URLs, retention, and deletion.

### Meetings already present
- `src/pages/Meetings.tsx` and `src/pages/MeetingCapture.tsx` provide scheduling and a native WebRTC meeting room with Supabase Realtime signalling, screen sharing, capture/chat panels, and recording.
- The meeting lifecycle, participant, media, transcript, decision, action, report, and analytics schema/RPCs already exist in migrations beginning `20260818400000`.
- `supabase/functions/transcribe-meeting/index.ts` exists and performs tenant/participant checks, verifies the exact registered meeting media path, transcribes, requests a summary, and saves transcript intelligence. `scripts/security/audit-meeting-transcription.mjs` checks important request and access boundaries.
- Presence of code/schema is not proof that the end-to-end customer journey works. Meeting lifecycle, recording, transcript, summary, report, permissions and recovery still require independent runtime evidence.
- The current media implementation is native WebRTC mesh. Preserve it behind its existing media boundary; do not replace it with Jitsi or LiveKit without a measured architecture decision.

### Known product gaps
- Documents Hub preview is not in-app yet (addressed by the first code change in this workstream).
- No verified first-class meeting document library/share panel is evidenced in the current room UI.
- No verified persistent meeting-to-document sharing relationship or guest-specific document access contract is evidenced.
- No verified document-level AI analysis lifecycle, citations/page references, or document Q&A interface is evidenced.
- Office document rendering/editing and real-time multi-user document editing are not part of the first implementation.

## 3. Product experience

### 3.1 Files
- Central library with folders, breadcrumbs, recent, starred, search, type/size/date metadata, bulk operations, and storage usage.
- Upload progress, retry, safe file-name handling, server-side MIME/type/size validation, duplicate policy, and explicit upload completion state.
- In-app PDF and image preview first; Office preview/editing only after a separately reviewed engine integration.
- Version history, restore, retention, recycle bin, and deletion recovery must be backed by real storage/metadata lifecycle contracts.

### 3.2 Document sharing
- Share to named internal people/teams and authorised external guests.
- Explicit permissions: view, comment, edit, download; default least privilege.
- Expiry, revoke, and audit for external links.
- Share references to canonical document IDs and preserve one source of truth.
- Every open, preview, download, AI request, and external share must re-authorize the current actor. A signed URL is a short-lived transport credential, not the authorization model.

### 3.3 Meeting document workspace
- Add a Documents tab/panel inside the live meeting workspace, alongside Chat and Capture.
- Host/authorised participants select existing business documents from Files or upload a new document through the canonical file flow.
- The meeting shows the document beside the participant/video area; users can follow the host's page, zoom, and use permitted annotation/comment actions.
- Presentation mode: host controls the active document/page; participants follow read-only.
- Collaboration mode: only explicitly authorised editors can comment or edit.
- Meeting guests receive access only to documents explicitly shared with that meeting, never blanket business-library access.
- The meeting history retains document references, who shared them, access mode, timestamps, and approved outcomes. Ending a meeting does not delete the original file.

### 3.4 AI document intelligence in meetings
Participants can request:
- Whole-document executive summary.
- Current-page/section summary.
- Explain this paragraph/clause in plain language.
- Extract names, dates, amounts, milestones, requirements and obligations.
- Identify missing information, inconsistencies, and questions to resolve.
- Compare two documents or compare the document with meeting notes.
- Draft proposed edits or a follow-up from confirmed meeting outcomes.

AI answers must cite document/page/section evidence where available, separate extracted facts from interpretation, disclose uncertainty, and say when the document does not support an answer. AI outputs remain **AI INFERRED** until a human confirms them. No automatic contract approval, financial posting, signature, external email, or other consequential action.

### 3.5 Meeting intelligence
- Transcription and meeting summary remain attached to the meeting record.
- AI can use a document only when that document was explicitly shared with the meeting and the requester has access.
- Meeting summaries distinguish spoken statements, document contents, decisions, and AI interpretation.
- Extracted actions/decisions are reviewable and editable before promotion into canonical Tasks/Claims.
- Keep recording/transcription consent, retention, and participant notice visible and auditable.

## 4. Canonical data and authorization boundaries

Reuse:
- `documents` / `document_folders` and private `documents` bucket for business files.
- Existing `meetings`, `meeting_participants`, `meeting_media`, `meeting_captures`, transcript, summary, decision, action, and report records.
- Existing staff/business membership helpers, audit/event mechanisms, Tasks, Claims, CRM, and notifications.

Proposed additive relationship (requires schema and RLS review before migration):
- `meeting_document_links`: meeting_id, business_id, document_id, shared_by_staff_id, access_mode (presentation/collaboration), permission snapshot, created_at, revoked_at.
- Enforce same-business ownership for meeting and document.
- Enforce meeting participant access and explicit guest grants.
- Re-check authorization on every document retrieval and AI analysis; do not rely on client-side filtering or an unguessable storage path.
- Avoid storing duplicate file blobs in `meeting-captures` when the source document already exists in `documents`.

AI processing records (design only until the existing schema is inspected):
- Track document analysis status, content hash/version, processor/model identifier, requested scope, source references, created_by, and failure state.
- Keep extracted content tenant-scoped and apply the same permissions as the source document.
- Do not expose embeddings or extracted text across tenant boundaries.

## 5. Candidate technology decisions

Adopt selectively, after compatibility, licence, maintenance, security, and cost review:
- Uppy for the upload interface; tus only if resumable uploads are needed by actual upload sizes/network evidence.
- PDF.js for in-app PDF rendering.
- Docling for server-side document parsing and structure-aware extraction; Tesseract.js remains available for existing client-side receipt OCR where appropriate.
- LlamaIndex is optional; first assess the existing Avenize retrieval/AI stack before introducing another orchestration framework.
- Tiptap + Yjs/Hocuspocus for native collaborative text documents only if the product requires simultaneous editing.
- ONLYOFFICE or Collabora for Office-format preview/editing only after commercial licensing and isolated-service costs are understood.
- Do not add LiveKit/Jitsi as a second meeting transport. Evaluate an SFU only when current WebRTC mesh participant/quality limits are measured.

## 6. Delivery sequence

### Phase 0 — Customer One safe baseline
1. In-app PDF/image preview (implemented on the isolated feature branch; verification pending).
2. Confirm private-bucket authorization and signed URL expiry for every supported file action.
3. Verify document uploads, rollback, delete/orphan cleanup, and tenant isolation.
4. Confirm meeting recording and transcript status honestly; no unsupported promises to the customer.

### Phase 1 — Meeting document sharing
1. Inspect live schema, RLS, bucket policies, and existing document share model.
2. Design and independently review additive meeting-document relationship and guest grants.
3. Add Documents panel to MeetingCapture with existing document picker.
4. Add host-controlled presentation mode and page-following.
5. Add tests for same-tenant, cross-tenant, non-participant, revoked share, guest, expired link, and refresh/rejoin cases.
6. No migration is applied to production as part of this phase without explicit release authorization.

### Phase 2 — AI document interpretation
1. Build a tenant- and document-authorized parsing pipeline.
2. Extract text, tables, page/section boundaries and source references.
3. Add document summary, page summary, question answering and extraction.
4. Add citations, uncertainty, prompt-injection resistance, size/token limits, retention and audit.
5. Add the in-meeting AI assistant using only explicitly shared documents.
6. Human review before creating Tasks, Claims, CRM updates, invoices, or communications.

### Phase 3 — Collaboration and advanced formats
1. Comments and annotations.
2. Tiptap/Yjs collaborative native documents where appropriate.
3. Office document preview/editing engine after licence and cost review.
4. Version comparison, restore, external sharing and approval workflows.
5. OCR for scans and advanced document automation.

## 7. Acceptance and certification

A phase is complete only with evidence for:
- UI flow works after refresh and on mobile/desktop.
- Correct tenant, role, meeting participant, guest and document permission checks.
- Private storage; no public URLs or direct object-path authorization.
- File type/size validation, malware/quarantine strategy, signed URL expiry and safe rendering.
- AI responses cite source passages/pages, distinguish facts from interpretation, and abstain when unsupported.
- AI cannot read documents the requester cannot open.
- Meeting sharing/revocation is reflected immediately in subsequent reads and AI calls.
- Meeting recording/transcription consent and retention are respected.
- Regression tests, typecheck/build, security gates and independent review pass on the exact commit.
- Production deployment, production migrations, secrets, and paid services remain separately authorized.

## 8. Explicit non-goals for the first release

- Replacing the existing Supabase storage or meeting transport.
- Building a full Google Drive/Dropbox clone.
- Claiming Word/Excel/PowerPoint editing before a licensed engine is integrated and tested.
- Giving meeting guests general access to company files.
- Treating AI summaries, extracted fields, decisions, or action items as confirmed business facts.
- Introducing a second identity, task, notification, decision, or document store.
