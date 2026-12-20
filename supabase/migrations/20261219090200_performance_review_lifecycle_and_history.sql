-- Appraisal lifecycle: distinct authorisation, finalised immutability, audited
-- corrections, and an acknowledgement that cannot be read as agreement.
--
-- Before this file an appraisal had two states that mattered — "exists" and
-- "does not exist". `status` was a free-text-ish column no code transitioned,
-- a completed review could be rewritten by any manager, and
-- `reviewee_acknowledged` was a boolean: a signature with no way to say "I
-- acknowledge this was discussed" without also implying "I agree with it".
--
-- This file adds the missing control plane. It deliberately does NOT add new
-- assessment features: it makes the existing record trustworthy.

-- PRECONDITION. 090000 tolerates a database where 023 never ran; this file
-- cannot. The correction ledger, the acknowledgement state and the immutability
-- guard are all about lifecycle columns, so a partial application would leave
-- the table with half a control plane and no way to tell. Failing immediately,
-- with this message, is the honest outcome.
DO $do$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'performance_reviews'
      AND column_name = 'reviewee_id'
  ) THEN
    RAISE EXCEPTION 'performance_reviews is the flat shape; 20261219090200 requires the 023 lifecycle columns'
      USING ERRCODE = '0A000';
  END IF;
END
$do$;

-- ---------------------------------------------------------------------------
-- A. Acknowledgement is a state, not a signature
-- ---------------------------------------------------------------------------
-- 'acknowledged_with_reservations' and 'declined' are first-class outcomes.
-- A review that records disagreement is more useful than a forced signature,
-- and it must be possible to tell the two apart later.

ALTER TABLE public.performance_reviews
  ADD COLUMN IF NOT EXISTS acknowledgement_state TEXT DEFAULT 'pending';

DO $do$
BEGIN
  IF to_regclass('public.performance_reviews') IS NULL THEN
    RETURN;
  END IF;

  -- Legacy rows: the boolean was the only record, so it maps to 'acknowledged'.
  UPDATE public.performance_reviews
     SET acknowledgement_state = 'acknowledged'
   WHERE acknowledgement_state IS NULL
      OR (acknowledgement_state = 'pending' AND reviewee_acknowledged IS TRUE);

  UPDATE public.performance_reviews
     SET acknowledgement_state = 'pending'
   WHERE acknowledgement_state IS NULL;

  ALTER TABLE public.performance_reviews
    ALTER COLUMN acknowledgement_state SET DEFAULT 'pending';

  BEGIN
    ALTER TABLE public.performance_reviews
      ADD CONSTRAINT performance_reviews_acknowledgement_state_check
      CHECK (acknowledgement_state IN
        ('pending', 'acknowledged', 'acknowledged_with_reservations', 'declined'));
  EXCEPTION WHEN duplicate_object THEN
    NULL;
  END;
END
$do$;

COMMENT ON COLUMN public.performance_reviews.acknowledgement_state IS
  'pending | acknowledged | acknowledged_with_reservations | declined. Acknowledged means "received and discussed", never "agreed with the rating".';

COMMENT ON COLUMN public.performance_reviews.reviewee_acknowledged IS
  'Derived from acknowledgement_state (state <> pending). Kept for existing readers; do not write directly.';

-- Keep the legacy boolean consistent with the state on every write.
CREATE OR REPLACE FUNCTION public.performance_review_sync_acknowledgement()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.acknowledgement_state IS NULL THEN
    NEW.acknowledgement_state := 'pending';
  END IF;

  NEW.reviewee_acknowledged := (NEW.acknowledgement_state <> 'pending');

  IF NEW.acknowledgement_state <> 'pending' AND NEW.reviewee_signed_at IS NULL THEN
    NEW.reviewee_signed_at := now();
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS performance_reviews_ack_sync ON public.performance_reviews;
CREATE TRIGGER performance_reviews_ack_sync
  BEFORE INSERT OR UPDATE ON public.performance_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.performance_review_sync_acknowledgement();

-- ---------------------------------------------------------------------------
-- B. A finalised review is immutable; corrections are audited
-- ---------------------------------------------------------------------------
-- The comparison is whole-row (`to_jsonb(NEW) - 'updated_at'`), not a hand
-- list of columns: a column added later is protected by default, which is the
-- failure mode a hand list always has.
--
-- Two governed RPCs may write through it, and each sets a transaction-local
-- flag only after it has authorised the caller:
--   correct_performance_review   -> app.performance_review_correction
--   acknowledge_performance_review -> app.performance_review_acknowledgement

CREATE OR REPLACE FUNCTION public.performance_review_guard_finalised()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.status IS NULL OR OLD.status NOT IN ('completed', 'cancelled') THEN
    RETURN NEW;
  END IF;

  IF coalesce(current_setting('app.performance_review_correction', true), '') = 'on'
     OR coalesce(current_setting('app.performance_review_acknowledgement', true), '') = 'on' THEN
    RETURN NEW;
  END IF;

  IF (to_jsonb(NEW) - 'updated_at') IS DISTINCT FROM (to_jsonb(OLD) - 'updated_at') THEN
    RAISE EXCEPTION
      'performance_reviews: review % is finalised; use correct_performance_review() to change it',
      OLD.id
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS performance_reviews_guard_finalised ON public.performance_reviews;
CREATE TRIGGER performance_reviews_guard_finalised
  BEFORE UPDATE ON public.performance_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.performance_review_guard_finalised();

CREATE TABLE IF NOT EXISTS public.performance_review_corrections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  review_id UUID NOT NULL REFERENCES public.performance_reviews(id) ON DELETE CASCADE,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  actor_staff_id UUID NOT NULL REFERENCES public.staff(id),
  reason TEXT NOT NULL,
  changes JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT performance_review_corrections_reason_check CHECK (length(btrim(reason)) >= 10),
  CONSTRAINT performance_review_corrections_changes_check CHECK (jsonb_typeof(changes) = 'object')
);

CREATE INDEX IF NOT EXISTS idx_performance_review_corrections_review
  ON public.performance_review_corrections (review_id, created_at DESC);

ALTER TABLE public.performance_review_corrections ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Corrections read" ON public.performance_review_corrections;
CREATE POLICY "Corrections read"
  ON public.performance_review_corrections
  FOR SELECT
  USING (
    business_id IN (SELECT business_id FROM public.get_current_staff())
    AND (
      EXISTS (
        SELECT 1 FROM public.get_current_staff() cs
        WHERE cs.business_id = performance_review_corrections.business_id
          AND cs.role IN ('owner', 'admin', 'manager')
      )
      OR EXISTS (
        SELECT 1 FROM public.performance_reviews r
        WHERE r.id = performance_review_corrections.review_id
          AND (
            r.reviewer_id IN (SELECT id FROM public.staff WHERE user_id = (SELECT auth.uid()))
            OR r.reviewee_id IN (SELECT id FROM public.staff WHERE user_id = (SELECT auth.uid()))
          )
      )
    )
  );

GRANT SELECT ON public.performance_review_corrections TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.performance_review_corrections FROM anon, authenticated;

-- ---------------------------------------------------------------------------
-- C. RPCs — one authorisation rule per operation
-- ---------------------------------------------------------------------------
-- Every function re-checks membership explicitly: a SECURITY DEFINER function
-- bypasses RLS, so the policy is not the control here.

CREATE OR REPLACE FUNCTION public.submit_performance_review(p_review_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_review RECORD;
  v_caller RECORD;
  v_next TEXT;
BEGIN
  SELECT id, business_id, staff_id, reviewer_id, status
    INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'review % not found', p_review_id USING ERRCODE = '42501';
  END IF;

  SELECT s.id, s.role INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id
   LIMIT 1;

  IF v_caller.id IS NULL THEN
    RAISE EXCEPTION 'not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF v_review.status IN ('completed', 'cancelled') THEN
    RAISE EXCEPTION 'review % is %; it cannot be submitted', p_review_id, v_review.status
      USING ERRCODE = '22023';
  END IF;

  IF v_caller.id = v_review.staff_id THEN
    -- The subject may only open their own self-assessment.
    IF v_review.status <> 'pending' THEN
      RAISE EXCEPTION 'the self-assessment is already submitted' USING ERRCODE = '22023';
    END IF;
    v_next := 'self_review';
  ELSIF v_caller.id = v_review.reviewer_id
        OR v_caller.role IN ('owner', 'admin', 'manager') THEN
    v_next := 'manager_review';
  ELSE
    RAISE EXCEPTION 'only the reviewer, the subject or a manager may submit this review'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.performance_reviews
     SET status = v_next
   WHERE id = p_review_id;

  RETURN jsonb_build_object('review_id', p_review_id, 'status', v_next);
END;
$$;

CREATE OR REPLACE FUNCTION public.sign_off_performance_review(p_review_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_review RECORD;
  v_caller RECORD;
BEGIN
  SELECT id, business_id, reviewer_id, status, reviewer_signed_at
    INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'review % not found', p_review_id USING ERRCODE = '42501';
  END IF;

  SELECT s.id, s.role INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id
   LIMIT 1;

  IF v_caller.id IS NULL
     OR NOT (v_caller.id = v_review.reviewer_id
             OR v_caller.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'only the reviewer or a manager may sign off this review'
      USING ERRCODE = '42501';
  END IF;

  IF v_review.reviewer_signed_at IS NOT NULL THEN
    RAISE EXCEPTION 'review % is already signed off', p_review_id USING ERRCODE = '22023';
  END IF;

  IF v_review.status NOT IN ('manager_review', 'calibration') THEN
    RAISE EXCEPTION 'a review must be in manager_review or calibration to be signed off (is %)',
      v_review.status
      USING ERRCODE = '22023';
  END IF;

  UPDATE public.performance_reviews
     SET status = 'completed',
         reviewer_signed_at = now()
   WHERE id = p_review_id;

  RETURN jsonb_build_object('review_id', p_review_id, 'status', 'completed');
END;
$$;

CREATE OR REPLACE FUNCTION public.acknowledge_performance_review(
  p_review_id UUID,
  p_state TEXT,
  p_comment TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_review RECORD;
  v_caller RECORD;
BEGIN
  IF p_state NOT IN ('acknowledged', 'acknowledged_with_reservations', 'declined') THEN
    RAISE EXCEPTION 'invalid acknowledgement state %', p_state USING ERRCODE = '22023';
  END IF;

  IF p_state IN ('acknowledged_with_reservations', 'declined')
     AND coalesce(btrim(p_comment), '') = '' THEN
    RAISE EXCEPTION 'a reservation or a refusal must state why' USING ERRCODE = '22023';
  END IF;

  SELECT id, business_id, staff_id, status
    INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'review % not found', p_review_id USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id
   LIMIT 1;

  -- Only the subject may acknowledge. A manager cannot acknowledge on their
  -- behalf, which is the whole point of the state.
  IF v_caller.id IS NULL OR v_caller.id <> v_review.staff_id THEN
    RAISE EXCEPTION 'only the subject of the review may acknowledge it'
      USING ERRCODE = '42501';
  END IF;

  IF v_review.status NOT IN ('manager_review', 'calibration', 'completed') THEN
    RAISE EXCEPTION 'the review is not ready for acknowledgement (is %)', v_review.status
      USING ERRCODE = '22023';
  END IF;

  PERFORM set_config('app.performance_review_acknowledgement', 'on', true);

  UPDATE public.performance_reviews
     SET acknowledgement_state = p_state,
         reviewee_comments = coalesce(p_comment, reviewee_comments)
   WHERE id = p_review_id;

  PERFORM set_config('app.performance_review_acknowledgement', 'off', true);

  RETURN jsonb_build_object(
    'review_id', p_review_id,
    'acknowledgement_state', p_state,
    'agrees_with_rating', false
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.correct_performance_review(
  p_review_id UUID,
  p_reason TEXT,
  p_changes JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_review RECORD;
  v_caller RECORD;
  v_key TEXT;
  v_sets TEXT := '';
  v_before JSONB;
  v_after JSONB;
  v_delta JSONB;
  v_correction_id UUID;
  v_allowed TEXT[] := ARRAY[
    'rating_overall', 'rating_quality', 'rating_productivity',
    'rating_communication', 'rating_teamwork', 'ratings',
    'strengths', 'areas_for_improvement', 'improvements', 'goals',
    'goals_achieved', 'goals_next_period', 'development_plan', 'status'
  ];
BEGIN
  IF coalesce(btrim(p_reason), '') = '' OR length(btrim(p_reason)) < 10 THEN
    RAISE EXCEPTION 'a correction needs a reason of at least 10 characters'
      USING ERRCODE = '22023';
  END IF;

  IF p_changes IS NULL OR jsonb_typeof(p_changes) <> 'object' OR p_changes = '{}'::jsonb THEN
    RAISE EXCEPTION 'p_changes must be a non-empty object' USING ERRCODE = '22023';
  END IF;

  SELECT id, business_id INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'review % not found', p_review_id USING ERRCODE = '42501';
  END IF;

  -- A correction rewrites a record about a person: owner/admin only.
  SELECT s.id, s.role INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id
   LIMIT 1;

  IF v_caller.id IS NULL OR v_caller.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'only an owner or an admin may correct a review'
      USING ERRCODE = '42501';
  END IF;

  SELECT to_jsonb(r) INTO v_before
    FROM public.performance_reviews r
   WHERE r.id = p_review_id;

  FOR v_key IN SELECT jsonb_object_keys(p_changes)
  LOOP
    IF NOT (v_key = ANY (v_allowed)) THEN
      RAISE EXCEPTION '% is not a correctable field', v_key USING ERRCODE = '22023';
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns c
      WHERE c.table_schema = 'public'
        AND c.table_name = 'performance_reviews'
        AND c.column_name = v_key
    ) THEN
      RAISE EXCEPTION 'performance_reviews has no column %', v_key USING ERRCODE = '22023';
    END IF;

    IF v_key = 'status' THEN
      IF (p_changes ->> 'status') NOT IN
         ('pending', 'self_review', 'manager_review', 'calibration', 'completed', 'cancelled') THEN
        RAISE EXCEPTION 'invalid status %', p_changes ->> 'status' USING ERRCODE = '22023';
      END IF;
    END IF;

    v_sets := v_sets || CASE
      WHEN v_key = 'ratings' THEN format('%I = $2 -> %L', v_key, v_key)
      WHEN v_key LIKE 'rating\_%' THEN format('%I = ($2 ->> %L)::numeric', v_key, v_key)
      ELSE format('%I = $2 ->> %L', v_key, v_key)
    END;
    v_sets := v_sets || ', ';
  END LOOP;

  v_sets := rtrim(v_sets, ', ');

  PERFORM set_config('app.performance_review_correction', 'on', true);

  EXECUTE format(
    'UPDATE public.performance_reviews SET %s, corrected_at = now(), corrected_by = $3 WHERE id = $1',
    v_sets
  ) USING p_review_id, p_changes, v_caller.id;

  PERFORM set_config('app.performance_review_correction', 'off', true);

  SELECT to_jsonb(r) INTO v_after
    FROM public.performance_reviews r
   WHERE r.id = p_review_id;

  SELECT jsonb_object_agg(
           k,
           jsonb_build_object('from', v_before -> k, 'to', v_after -> k)
         )
    INTO v_delta
    FROM jsonb_object_keys(p_changes) AS k;

  INSERT INTO public.performance_review_corrections
    (review_id, business_id, actor_staff_id, reason, changes)
  VALUES
    (p_review_id, v_review.business_id, v_caller.id, btrim(p_reason), v_delta)
  RETURNING id INTO v_correction_id;

  RETURN jsonb_build_object(
    'correction_id', v_correction_id,
    'review_id', p_review_id,
    'changes', v_delta
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- D. Grants and correction bookkeeping columns
-- ---------------------------------------------------------------------------

ALTER TABLE public.performance_reviews
  ADD COLUMN IF NOT EXISTS corrected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS corrected_by UUID REFERENCES public.staff(id);

REVOKE ALL ON FUNCTION public.submit_performance_review(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sign_off_performance_review(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.acknowledge_performance_review(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.correct_performance_review(UUID, TEXT, JSONB) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.submit_performance_review(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sign_off_performance_review(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.acknowledge_performance_review(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.correct_performance_review(UUID, TEXT, JSONB) TO authenticated;

-- One cycle per subject, including rows with no stated period: two open-ended
-- appraisals for the same person are the same ambiguity as two "Q1 2026" ones.
DO $do$
BEGIN
  IF to_regclass('public.performance_reviews') IS NULL THEN
    RETURN;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'performance_reviews'
      AND column_name = 'reviewee_id'
  ) THEN
    RETURN;
  END IF;

  BEGIN
    DROP INDEX IF EXISTS public.uq_performance_reviews_subject_period;
    CREATE UNIQUE INDEX uq_performance_reviews_subject_period
      ON public.performance_reviews
      (business_id, staff_id, coalesce(review_period, 'unstated'));
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'performance_reviews already holds duplicate (subject, period) rows; uniqueness not enforced';
  END;
END
$do$;
