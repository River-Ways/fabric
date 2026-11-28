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

-- Receipt upload helpers may exist in long-lived databases even when they
-- are absent from a clean repository replay. Preserve the authenticated-only
-- grant when present, while keeping fresh replay independent of legacy objects.
DO $upload_rpc_grants$
BEGIN
  IF to_regprocedure('public.generate_receipt_signed_path(uuid)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.generate_receipt_signed_path(uuid) FROM PUBLIC, anon';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.generate_receipt_signed_path(uuid) TO authenticated';
  END IF;

  -- A legacy event-trigger callback may exist in long-lived databases but is
  -- intentionally absent from the clean repository replay.
  IF to_regprocedure('public.rls_auto_enable()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated';
  END IF;
END
$upload_rpc_grants$;
