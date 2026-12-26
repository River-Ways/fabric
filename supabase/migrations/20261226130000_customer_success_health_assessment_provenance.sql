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
  ADD COLUMN IF NOT EXISTS health_assessment_source TEXT NOT NULL DEFAULT 'not_assessed'
    CHECK (health_assessment_source IN ('not_assessed','legacy_unverified','manual')),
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


-- Keep legacy values readable but immutable until a staff member explicitly
-- converts them into a provenance-backed manual assessment.

CREATE OR REPLACE FUNCTION public.enforce_customer_success_health_provenance()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_assessment_changed BOOLEAN := false;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_assessment_changed := true;
  ELSE
    v_assessment_changed :=
      NEW.health_score IS DISTINCT FROM OLD.health_score
      OR NEW.health_status IS DISTINCT FROM OLD.health_status
      OR NEW.health_assessment_source IS DISTINCT FROM OLD.health_assessment_source
      OR NEW.health_assessed_at IS DISTINCT FROM OLD.health_assessed_at
      OR NEW.health_assessed_by IS DISTINCT FROM OLD.health_assessed_by
      OR NEW.health_assessment_note IS DISTINCT FROM OLD.health_assessment_note;
  END IF;

  IF NEW.health_assessment_source = 'legacy_unverified' THEN
    IF TG_OP <> 'UPDATE' THEN
      RAISE EXCEPTION 'Legacy health values cannot be created by new records'
        USING ERRCODE = '23514';
    END IF;
    IF OLD.health_assessment_source IS DISTINCT FROM 'legacy_unverified'
       OR v_assessment_changed THEN
      RAISE EXCEPTION 'Legacy health values are unverified and immutable until explicitly reassessed'
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.health_assessment_source = 'not_assessed' THEN
    IF NEW.health_score IS NOT NULL
       OR NEW.health_status <> 'not_assessed'
       OR NEW.health_assessed_at IS NOT NULL
       OR NEW.health_assessed_by IS NOT NULL
       OR NEW.health_assessment_note IS NOT NULL THEN
      RAISE EXCEPTION 'Unassessed health must not contain a score or assessment provenance'
        USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.health_assessment_source = 'manual' THEN
    IF NOT v_assessment_changed THEN
      RETURN NEW;
    END IF;

    IF NEW.health_score IS NULL OR NEW.health_score < 0 OR NEW.health_score > 100
       OR NEW.health_status = 'not_assessed'
       OR NULLIF(BTRIM(NEW.health_assessment_note), '') IS NULL
       OR length(NEW.health_assessment_note) > 1000 THEN
      RAISE EXCEPTION 'Manual health assessment requires a 0-100 score, status and rationale'
        USING ERRCODE = '23514';
    END IF;

    SELECT * INTO v_actor
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    LIMIT 1;

    IF v_actor.id IS NULL THEN
      RAISE EXCEPTION 'Health assessment must be made by active staff of this business'
        USING ERRCODE = '42501';
    END IF;

    -- The database, not the browser, owns assessor attribution and timestamp.
    NEW.health_assessed_by := v_actor.id;
    NEW.health_assessed_at := now();
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS enforce_customer_success_health_provenance_trg
  ON public.customer_success_accounts;
CREATE TRIGGER enforce_customer_success_health_provenance_trg
  BEFORE INSERT OR UPDATE
  ON public.customer_success_accounts
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_customer_success_health_provenance();
