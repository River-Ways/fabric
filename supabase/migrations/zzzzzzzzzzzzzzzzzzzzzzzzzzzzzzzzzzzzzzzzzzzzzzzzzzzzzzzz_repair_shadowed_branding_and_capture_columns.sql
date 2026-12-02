-- Repair two columns that the chain declares inside CREATE TABLE IF NOT EXISTS
-- and therefore never lands on a database where the table already existed.
--
-- Measured against the live database (2026-12-02, read-only):
--   business_branding.custom_name / custom_tagline  -> declared in
--     012_custom_branding.sql, absent live; the table already existed with a
--     different shape, so the CREATE was a silent skip.
--   meeting_captures.deleted_at -> declared in
--     20260818500000_meeting_recording_capture_phase_b.sql, absent live for the
--     same reason.
--
-- Re-applying either file does NOT fix this: both columns are inside a
-- CREATE TABLE IF NOT EXISTS block, which is a no-op once the table exists.
-- Only an ALTER can add them, which is why this file exists.
--
-- Additive and idempotent. No value is invented: custom_name/custom_tagline stay
-- NULL (NULL means "no override", which is what the branding surface expects),
-- and deleted_at stays NULL (NULL means "not deleted").
--
-- These columns do not converge the table shapes: live and the chain still
-- describe different designs for business_branding (live has brand_name,
-- tagline, brand_pattern; the chain expects custom_name/custom_tagline). This
-- file closes the frontend-visible gap only. Reconciling the two designs is a
-- separate decision and must not be inferred from this migration.

BEGIN;

ALTER TABLE public.business_branding
  ADD COLUMN IF NOT EXISTS custom_name    TEXT,
  ADD COLUMN IF NOT EXISTS custom_tagline TEXT;

COMMENT ON COLUMN public.business_branding.custom_name IS
  'Optional override for the workspace display name. NULL means "use brand_name".';
COMMENT ON COLUMN public.business_branding.custom_tagline IS
  'Optional override for the workspace tagline. NULL means "use tagline".';

ALTER TABLE public.meeting_captures
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

COMMENT ON COLUMN public.meeting_captures.deleted_at IS
  'Soft-delete marker. NULL means the capture is live.';

CREATE INDEX IF NOT EXISTS idx_meeting_captures_live
  ON public.meeting_captures (business_id, created_at DESC)
  WHERE deleted_at IS NULL;

COMMIT;
