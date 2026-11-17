# DOMAIN: FILES

**Purpose:** the formal file lifecycle — Upload → Validation → Storage → Permissions
→ Processing → Preview → Usage → Retention → Deletion — tenant-isolated, with storage
paths NEVER serving as an authorization mechanism.

**Entities:** storage buckets (all PRIVATE: avatars, documents, signatures,
meeting-recordings, capture-attachments, receipts, brand-assets) + per-domain
metadata tables (meeting_media, capture_attachments, receipt_documents,
company_documents/staff_documents).

**States:** upload pending → scan pending/scanning → clean → available; infected →
failed/rejected; scanner error → quarantined and retryable. The canonical `documents`
ledger also covers `company_documents` and signature-request uploads; external
signers receive a short-lived URL only after the document scan is clean. Only the trusted
service-role scanner may write scan evidence. Existing historical files default
to pending and must be rescanned before they can be previewed or processed.
Retention → expired (expire_recordings sweeper); deletion returns the path for
storage cleanup (no orphans).

**User flows:** create-upload-path RPC (validates + returns private path) → client
uploads (XHR with progress) → finalize metadata only → malware scan (ClamAV
service) → clean verdict → access via signed-URL RPC + storage RLS → processing
(OCR/transcription where applicable). OCR, transcription, previews, and signed
downloads are blocked until the clean verdict is recorded.

**Permissions:** metadata RPCs verify membership; storage SELECT policies also
require a matching clean-scanned metadata row, so direct createSignedUrl calls
cannot bypass the malware gate. Upload objects are immutable after initial write; no tenant UPDATE policy
permits replacing bytes before or after a scan. Tenant path checks use TEXT comparisons where applicable.

**Database:** bucket creation migrations (030/046/1001/20260819050000/...);
storage RLS policies per bucket.

**APIs:** create_recording_upload_path / finalize_recording /
generate_recording_signed_url; create_capture_attachment / finalize /
generate_capture_attachment_url; create_receipt_upload_path /
generate_receipt_signed_path; claim_pending_upload_scans /
complete_upload_malware_scan; `scan-uploads` and `signature-document` Edge Functions.

**Events:** uploads/captures emit business_events via their parent flows.

**Notifications:** via parent domain (meeting report ready, receipt confirmed).

**Analytics:** storage usage is a candidate entitlement limit (see ENTITLEMENTS.md
— storage limits are defined there as a class; per-business metering rides on
metadata tables' size_bytes).

**AI interaction:** processing step (OCR/Whisper) under the anti-fabrication
contract; results are AI INFERRED until USER CONFIRMED.

**Failure states:** upload fails → failed status + retry; scanner error/timeout →
remains quarantined and retryable; infected verdict → failed/rejected and never
available; finalize without a scan → stays pending; signed URL for pending object
→ NULL (gate).

**Recovery:** delete returns the storage path; retention sweepers mark expired.

**Security:** threat model §7 (malicious uploads). Validation server-side (mime
allowlist + size caps). NEVER getPublicUrl on a private bucket (constitutional
violation — the Session 24/26 boundary).

**Accessibility:** upload progress announced; previews have alt text.

**Performance:** client-side compression before upload (images >300KB, skip gifs);
signed URLs short-lived.

**Tests:** quickCaptureMultimodal (path boundary, caps); capture malware E2E
(quarantine → service-role clean verdict → unlock + cross-business denial);
`16_upload_malware_quarantine_contract.sql` (scan columns, triggers, role grants,
storage SELECT gates, and no tenant overwrite policies).

**Definition of Done:** no file is publicly addressable; every file traces to a
tenant; retention and deletion are real, not aspirational.
