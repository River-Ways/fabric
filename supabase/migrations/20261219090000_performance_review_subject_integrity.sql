-- performance_reviews exists in two shapes.
--   023_company_home_blocks.sql : the lifecycle model (business_id, reviewee_id,
--                                 review_type, status, ratings JSONB, sign-off,
--                                 compensation review)
--   032_fix_plan_pricing.sql    : the flat model (staff_id, review_period,
--                                 rating_quality/productivity/communication/
--                                 teamwork, goals_achieved/goals_next_period)
-- 032's CREATE TABLE IF NOT EXISTS is a no-op against the table 023 already
-- created, so the live table carries BOTH sets of columns. business_id and
-- reviewee_id stay NOT NULL from 023, but the flat writer only knows staff_id,
-- so every appraisal insert from the UI failed with
--   null value in column "business_id" ... violates not-null constraint.
--
-- A review has ONE subject. reviewee_id and staff_id are two names for it, and
-- business_id is derivable from it. Deriving them here means no writer can
-- create a review that is unattributed or cross-tenant, and no writer can
-- record a subject and a reviewee that disagree.

CREATE OR REPLACE FUNCTION public.performance_review_derive_subject()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_business_id UUID;
BEGIN
  IF NEW.staff_id IS NULL THEN
    RAISE EXCEPTION 'performance_reviews requires staff_id (the review subject)'
      USING ERRCODE = '23502';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = NEW.staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'performance_reviews.staff_id % does not exist', NEW.staff_id
      USING ERRCODE = '23503';
  END IF;

  IF NEW.business_id IS NULL THEN
    NEW.business_id := v_business_id;
  ELSIF NEW.business_id <> v_business_id THEN
    -- A staff row belongs to exactly one business; a review cannot attribute
    -- it to another tenant.
    RAISE EXCEPTION 'performance_reviews: staff_id % belongs to business %, not %',
      NEW.staff_id, v_business_id, NEW.business_id
      USING ERRCODE = '42501';
  END IF;

  IF NEW.reviewee_id IS NULL THEN
    NEW.reviewee_id := NEW.staff_id;
  ELSIF NEW.reviewee_id <> NEW.staff_id THEN
    RAISE EXCEPTION 'performance_reviews: reviewee_id % must equal staff_id %',
      NEW.reviewee_id, NEW.staff_id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DO $do$
BEGIN
  IF to_regclass('public.performance_reviews') IS NULL THEN
    RETURN;
  END IF;

  -- A database where 023 never created the table has the flat shape only:
  -- no business_id/reviewee_id, and it is self-consistent. Only attach the
  -- guard where the lifecycle columns exist.
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'performance_reviews'
      AND column_name = 'reviewee_id'
  ) THEN
    RETURN;
  END IF;

  DROP TRIGGER IF EXISTS performance_reviews_derive_subject ON public.performance_reviews;
  CREATE TRIGGER performance_reviews_derive_subject
    BEFORE INSERT OR UPDATE OF staff_id, business_id, reviewee_id
    ON public.performance_reviews
    FOR EACH ROW
    EXECUTE FUNCTION public.performance_review_derive_subject();

  -- One appraisal cycle per subject. Pre-existing duplicates are left alone:
  -- this is a forward guard, not a retroactive deletion of recorded reviews.
  BEGIN
    CREATE UNIQUE INDEX IF NOT EXISTS uq_performance_reviews_subject_period
      ON public.performance_reviews (business_id, staff_id, review_period)
      WHERE review_period IS NOT NULL;
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'performance_reviews already holds duplicate (staff, period) rows; uniqueness not enforced';
  END;
END
$do$;

COMMENT ON FUNCTION public.performance_review_derive_subject() IS
  'Derives business_id and reviewee_id from the review subject (staff_id) and refuses a cross-tenant attribution.';
