# Avenize Storage Security Standard

- Public buckets are limited to intentionally public media.
- Business documents, receipts, meeting captures, recordings, signatures and exports are private.
- Private files require authenticated membership authorization and short-lived signed URLs.
- Uploads have bucket-level size/MIME limits plus application validation.
- Object paths are never authorization.
- File names and client MIME headers are untrusted.
- Sensitive exports are never public.
- Meeting media has the same tenant boundary as the meeting record.
- High-risk untrusted documents must be scanned/quarantined before downstream AI processing.
- Retention/deletion follows organization retention policy and legal holds.
