-- Customer Success health must distinguish unknown from assessed.
-- Existing values are preserved but explicitly marked as legacy/unverified.
-- New accounts begin unassessed; no synthetic score or status is created.

ALTER TABLE public.customer_success_accounts
  ALTER COLUMN health_score DROP NOT NULL,
  ALTER COLUMN health_score DROP DEFAULT,
  ALTER COLUMN health_status DROP DEFAULT;

ALTER TABLE public.customer_success_accounts
  DROP CONSTRAINT IF EXISTS customer_success_accounts_health_status_check;

ALTER TABLE public.customer_success_accounts
  ADD CONSTRAINT customer_success_accounts_health_status_check
  CHECK (health_status IN ('not_assessed','healthy','watch','at_risk','critical'));

ALTER TABLE public.customer_success_accounts
  ADD COLUMN IF NOT EXISTS health_assessment_source TEXT NOT NULL DEFAULT 'legacy_unverified'
    CHECK (health_assessment_source IN ('not_assessed','legacy_unverified','manual','evidence_derived')),
  ADD COLUMN IF NOT EXISTS health_assessed_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS health_assessed_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS health_assessment_note TEXT;

-- Preserve existing score/status values for auditability, but never imply that
-- historic default values were evidence-based. The UI labels these as unverified.
UPDATE public.customer_success_accounts
SET health_assessment_source = 'legacy_unverified'
WHERE health_assessment_source IS DISTINCT FROM 'legacy_unverified'
  AND health_assessed_at IS NULL
  AND health_assessed_by IS NULL;

-- New rows have no health opinion until a human assessment or validated model exists.
ALTER TABLE public.customer_success_accounts
  ALTER COLUMN health_status SET DEFAULT 'not_assessed';

COMMENT ON COLUMN public.customer_success_accounts.health_score IS
  'Nullable customer-success health score. NULL means not assessed; legacy values are unverified until reviewed.';
COMMENT ON COLUMN public.customer_success_accounts.health_status IS
  'Customer-success status. not_assessed is the only valid default; assessed states require recorded provenance.';
COMMENT ON COLUMN public.customer_success_accounts.health_assessment_source IS
  'Provenance of health assessment: not_assessed, legacy_unverified, manual, or evidence_derived. Evidence-derived requires a validated documented model.';
COMMENT ON COLUMN public.customer_success_accounts.health_assessed_at IS
  'Timestamp of the latest explicit health assessment.';
COMMENT ON COLUMN public.customer_success_accounts.health_assessed_by IS
  'Staff member responsible for the latest manual health assessment.';
COMMENT ON COLUMN public.customer_success_accounts.health_assessment_note IS
  'Human-readable rationale for a manual health assessment; do not store sensitive personal data.';
