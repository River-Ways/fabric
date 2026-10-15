-- ============================================
-- Staff lifecycle RPCs write columns that never existed
-- ============================================
-- `deactivate_staff` / `reactivate_staff` (and the offboarding path) set:
--
--     deactivated_at, deactivated_by, deactivation_reason
--
-- Three migrations write them —
--   20260914172144_security_harden_staff_lifecycle_authority_v1
--   20260924230001_staff_lifecycle_reproducibility
--   20260924230200_staff_offboarding_data_continuity
-- — and no migration ever creates them. Verified on a full replay: the `staff`
-- table has none of the three.
--
-- Effect: offboarding a member fails with `42703 column "deactivated_at" of
-- relation "staff" does not exist`, so a business cannot remove a member, and
-- the reverse path (reactivate) fails the same way. Caught by
-- tests/database/38_multi_user_journeys.sql, which drives the real journey
-- rather than reading the source.
--
-- Additive and idempotent. `deactivated_at`/`deactivated_by` are the audit trail
-- for a security-relevant action, so they are recorded rather than dropped from
-- the function. Backfill leaves existing inactive members with a NULL timestamp
-- (their real deactivation time is unknown — inventing one would be worse).
-- Sorts last (25 z's, same depth as the invite closure; independent of it).
-- ============================================

BEGIN;

ALTER TABLE public.staff
  ADD COLUMN IF NOT EXISTS deactivated_at      TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS deactivated_by      UUID,
  ADD COLUMN IF NOT EXISTS deactivation_reason TEXT;

COMMENT ON COLUMN public.staff.deactivated_at IS
  'When the member was deactivated. Written by deactivate_staff; NULL while active.';
COMMENT ON COLUMN public.staff.deactivated_by IS
  'Staff row that performed the deactivation (audit trail).';
COMMENT ON COLUMN public.staff.deactivation_reason IS
  'Operator-supplied reason for deactivation.';

-- Fail loudly if the columns the lifecycle RPCs need are still absent.
DO $assert$
DECLARE v_missing text;
BEGIN
  SELECT string_agg(c, ', ') INTO v_missing
  FROM unnest(ARRAY['deactivated_at','deactivated_by','deactivation_reason']) AS c
  WHERE NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'staff' AND column_name = c
  );
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'staff lifecycle columns still missing: %', v_missing;
  END IF;
END
$assert$;

COMMIT;
