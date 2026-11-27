-- Close default PUBLIC EXECUTE grants on upload/recording SECURITY DEFINER RPCs.
-- These entry points are for authenticated business members, never anonymous callers.
-- Keep membership checks inside each function; grants are an additional boundary.

REVOKE ALL ON FUNCTION public.create_recording_upload_path(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(uuid, uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.finalize_capture_attachment(uuid, bigint, integer, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_capture_attachment(uuid, bigint, integer, integer, integer) TO authenticated;

REVOKE ALL ON FUNCTION public.finalize_receipt_extraction(uuid, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_receipt_extraction(uuid, text, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.finalize_recording(text, integer, bigint, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_recording(text, integer, bigint, uuid, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.generate_capture_attachment_url(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_capture_attachment_url(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.generate_receipt_signed_path(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_receipt_signed_path(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.generate_recording_signed_url(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_recording_signed_url(text, integer) TO authenticated;

-- This invoker helper is used by authenticated RLS policies and membership checks.
REVOKE ALL ON FUNCTION public.get_current_staff() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_staff() TO authenticated;

-- Event-trigger callbacks are invoked by PostgreSQL, not through the Data API.
REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated;
