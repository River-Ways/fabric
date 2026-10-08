-- Workflow runtime hardening: avoid PL/pgSQL variable/column ambiguity
-- in direct-message and document-sharing steps.
--
-- Superseded: this textually patched execute_business_workflow through
-- pg_get_functiondef. Two defects made it worse than the problem it targeted:
--   1. `channel_id:=` is a SUBSTRING of `v_channel_id:=`, so the rename pass
--      rewrote already-correct code into `v_v_channel_id:=` and the function
--      stopped compiling with "v_v_channel_id is not a known variable".
--   2. Patching the stored function body leaves the source migration wrong, so
--      any fresh replay reintroduces the original bug.
-- 20260924225500_workflow_document_sharing_runtime_fix.sql now declares and uses
-- v_channel_id directly, so the workaround is a no-op kept only for history.
DO $noop$
BEGIN
  NULL;
END
$noop$;
