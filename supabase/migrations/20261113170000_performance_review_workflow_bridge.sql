-- Bridge the legacy Appraisals UI shape to the canonical 023 performance_reviews model.
ALTER TABLE public.performance_reviews
  ADD COLUMN IF NOT EXISTS staff_id UUID REFERENCES public.staff(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS created_by UUID REFERENCES public.staff(id) ON DELETE SET NULL;

UPDATE public.performance_reviews
   SET staff_id = reviewee_id
 WHERE staff_id IS NULL;

UPDATE public.performance_reviews
   SET created_by = reviewer_id
 WHERE created_by IS NULL;

CREATE INDEX IF NOT EXISTS idx_performance_reviews_business_reviewee_created
  ON public.performance_reviews (business_id, reviewee_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.sync_performance_review_legacy_columns()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_reviewee_business_id uuid;
  v_actor public.staff%ROWTYPE;
  v_assigned_reviewer public.staff%ROWTYPE;
  v_actor_count INTEGER;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.reviewee_id := COALESCE(NEW.reviewee_id, NEW.staff_id);
    NEW.staff_id := COALESCE(NEW.staff_id, NEW.reviewee_id);

    IF NEW.reviewee_id IS NULL OR NEW.staff_id IS DISTINCT FROM NEW.reviewee_id THEN
      RAISE EXCEPTION 'REVIEWEE_REQUIRED' USING ERRCODE = '22023';
    END IF;

    SELECT s.business_id
      INTO v_reviewee_business_id
      FROM public.staff s
     WHERE s.id = NEW.reviewee_id
       AND COALESCE(s.is_active, true)
       AND COALESCE(s.active, true);

    IF v_reviewee_business_id IS NULL THEN
      RAISE EXCEPTION 'REVIEWEE_NOT_ACTIVE' USING ERRCODE = '42501';
    END IF;

    IF NEW.business_id IS NOT NULL
       AND NEW.business_id IS DISTINCT FROM v_reviewee_business_id THEN
      RAISE EXCEPTION 'REVIEW_BUSINESS_MISMATCH' USING ERRCODE = '42501';
    END IF;
    NEW.business_id := v_reviewee_business_id;

    SELECT COUNT(*) INTO v_actor_count
      FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true)
       AND COALESCE(s.active, true);
    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'REVIEW_CREATE_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    SELECT s.*
      INTO v_actor
      FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true)
       AND COALESCE(s.active, true);

    IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'REVIEW_CREATE_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    IF NEW.reviewer_id IS NULL THEN
      NEW.reviewer_id := v_actor.id;
    ELSE
      SELECT s.* INTO v_assigned_reviewer
        FROM public.staff s
       WHERE s.id = NEW.reviewer_id
         AND s.business_id = NEW.business_id
         AND COALESCE(s.is_active, true)
         AND COALESCE(s.active, true)
         AND s.role IN ('owner', 'admin', 'manager');
      IF NOT FOUND THEN
        RAISE EXCEPTION 'REVIEWER_NOT_AUTHORIZED' USING ERRCODE = '42501';
      END IF;
    END IF;

    IF NEW.created_by IS NOT NULL AND NEW.created_by IS DISTINCT FROM v_actor.id THEN
      RAISE EXCEPTION 'REVIEW_CREATOR_IMPERSONATION_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
    NEW.created_by := v_actor.id;

    IF NEW.reviewee_id = NEW.reviewer_id
       AND COALESCE(NEW.review_type, 'annual') NOT IN ('peer', '360') THEN
      RAISE EXCEPTION 'SELF_REVIEW_NOT_ALLOWED' USING ERRCODE = '42501';
    END IF;

    NEW.overall_rating := COALESCE(NEW.overall_rating, NEW.rating_overall);
    NEW.rating_overall := COALESCE(NEW.rating_overall, NEW.overall_rating);
    NEW.ratings := COALESCE(NEW.ratings, '{}'::jsonb) ||
      jsonb_strip_nulls(jsonb_build_object(
        'quality', NEW.rating_quality,
        'productivity', NEW.rating_productivity,
        'communication', NEW.rating_communication,
        'teamwork', NEW.rating_teamwork
      ));
    NEW.areas_for_improvement := COALESCE(NEW.areas_for_improvement, NEW.improvements);
    NEW.improvements := COALESCE(NEW.improvements, NEW.areas_for_improvement);
    NEW.goals := COALESCE(NEW.goals, NEW.goals_achieved);
    NEW.development_plan := COALESCE(NEW.development_plan, NEW.goals_next_period);

    IF NEW.status = 'pending' AND NEW.overall_rating IS NOT NULL THEN
      NEW.status := 'manager_review';
      NEW.reviewer_signed_at := COALESCE(NEW.reviewer_signed_at, NOW());
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.business_id IS DISTINCT FROM OLD.business_id
     OR NEW.reviewee_id IS DISTINCT FROM OLD.reviewee_id
     OR NEW.staff_id IS DISTINCT FROM OLD.staff_id
     OR NEW.reviewer_id IS DISTINCT FROM OLD.reviewer_id
     OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
    RAISE EXCEPTION 'REVIEW_IDENTITY_IMMUTABLE' USING ERRCODE = '42501';
  END IF;

  -- The reviewee may only acknowledge their own completed manager review.
  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = OLD.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'REVIEW_UPDATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  SELECT s.*
    INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = OLD.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);

  IF FOUND AND v_actor.id = OLD.reviewee_id
     AND NEW.reviewee_acknowledged IS TRUE
     AND OLD.reviewee_acknowledged IS FALSE
     AND NEW.reviewee_signed_at IS NOT NULL
     AND NEW.status = 'completed'
     AND NEW.reviewer_signed_at IS NOT DISTINCT FROM OLD.reviewer_signed_at
     AND NEW.overall_rating IS NOT DISTINCT FROM OLD.overall_rating
     AND NEW.ratings IS NOT DISTINCT FROM OLD.ratings
     AND NEW.strengths IS NOT DISTINCT FROM OLD.strengths
     AND NEW.areas_for_improvement IS NOT DISTINCT FROM OLD.areas_for_improvement
     AND NEW.goals IS NOT DISTINCT FROM OLD.goals
     AND NEW.development_plan IS NOT DISTINCT FROM OLD.development_plan THEN
    RETURN NEW;
  END IF;

  IF (NEW.reviewee_acknowledged IS DISTINCT FROM OLD.reviewee_acknowledged
      OR NEW.reviewee_signed_at IS DISTINCT FROM OLD.reviewee_signed_at
      OR NEW.reviewee_comments IS DISTINCT FROM OLD.reviewee_comments)
     AND v_actor.id IS DISTINCT FROM OLD.reviewee_id
     AND v_actor.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'REVIEW_ACKNOWLEDGEMENT_IMPERSONATION_FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager')
     OR (v_actor.id NOT IN (OLD.reviewer_id, OLD.created_by)
         AND v_actor.role NOT IN ('owner', 'admin')) THEN
    RAISE EXCEPTION 'REVIEW_UPDATE_FORBIDDEN' USING ERRCODE = '42501';
  END IF;

  IF NEW.rating_overall IS DISTINCT FROM OLD.rating_overall THEN
    NEW.overall_rating := NEW.rating_overall;
  ELSE
    NEW.rating_overall := NEW.overall_rating;
  END IF;
  NEW.ratings := COALESCE(OLD.ratings, '{}'::jsonb) ||
    jsonb_strip_nulls(jsonb_build_object(
      'quality', NEW.rating_quality,
      'productivity', NEW.rating_productivity,
      'communication', NEW.rating_communication,
      'teamwork', NEW.rating_teamwork
    ));
  IF NEW.improvements IS DISTINCT FROM OLD.improvements THEN
    NEW.areas_for_improvement := NEW.improvements;
  ELSE
    NEW.improvements := NEW.areas_for_improvement;
  END IF;
  IF NEW.goals_achieved IS DISTINCT FROM OLD.goals_achieved THEN
    NEW.goals := NEW.goals_achieved;
  ELSE
    NEW.goals_achieved := NEW.goals;
  END IF;
  IF NEW.goals_next_period IS DISTINCT FROM OLD.goals_next_period THEN
    NEW.development_plan := NEW.goals_next_period;
  ELSE
    NEW.goals_next_period := NEW.development_plan;
  END IF;
  IF NEW.overall_rating IS DISTINCT FROM OLD.overall_rating
     OR NEW.ratings IS DISTINCT FROM OLD.ratings THEN
    NEW.reviewer_signed_at := NOW();
    IF NEW.status = 'pending' THEN NEW.status := 'manager_review'; END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_performance_review_legacy_columns() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS performance_reviews_legacy_bridge ON public.performance_reviews;
CREATE TRIGGER performance_reviews_legacy_bridge
BEFORE INSERT OR UPDATE ON public.performance_reviews
FOR EACH ROW EXECUTE FUNCTION public.sync_performance_review_legacy_columns();

-- Replace the old owner/manager-only FOR ALL policy with explicit tenant- and
-- role-scoped read/insert/update policies. No direct delete policy is granted.
DROP POLICY IF EXISTS "Reviews manage" ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_manager_read ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_manager_insert ON public.performance_reviews;
DROP POLICY IF EXISTS performance_reviews_manager_update ON public.performance_reviews;

CREATE POLICY performance_reviews_manager_read
  ON public.performance_reviews FOR SELECT TO authenticated
  USING (business_id IN (
    SELECT s.business_id FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin', 'manager')
  ));
 
-- Employees may read only their own review once it is ready for acknowledgement
-- or completed. Manager access remains business-wide through the policy above.
DROP POLICY IF EXISTS performance_reviews_reviewee_read ON public.performance_reviews;
CREATE POLICY performance_reviews_reviewee_read
  ON public.performance_reviews FOR SELECT TO authenticated
  USING (
    status IN ('manager_review', 'completed')
    AND reviewee_id IN (
      SELECT s.id FROM public.staff s
       WHERE s.user_id = (SELECT auth.uid())
         AND s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true)
         AND COALESCE(s.active, true)
    )
  );

CREATE POLICY performance_reviews_manager_insert
  ON public.performance_reviews FOR INSERT TO authenticated
  WITH CHECK (
    business_id IN (
      SELECT s.business_id FROM public.staff s
       WHERE s.user_id = auth.uid()
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
         AND s.role IN ('owner', 'admin', 'manager')
    )
    AND created_by IN (
      SELECT s.id FROM public.staff s
       WHERE s.user_id = auth.uid()
         AND s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
    AND reviewer_id IN (
      SELECT s.id FROM public.staff s
       WHERE s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
         AND s.role IN ('owner', 'admin', 'manager')
    )
    AND reviewee_id IN (
      SELECT s.id FROM public.staff s
       WHERE s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
  );

CREATE POLICY performance_reviews_manager_update
  ON public.performance_reviews FOR UPDATE TO authenticated
  USING (business_id IN (
    SELECT s.business_id FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin', 'manager')
  ))
  WITH CHECK (
    business_id IN (
      SELECT s.business_id FROM public.staff s
       WHERE s.user_id = auth.uid()
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
         AND s.role IN ('owner', 'admin', 'manager')
    )
    AND reviewer_id IN (
      SELECT s.id FROM public.staff s
       WHERE s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
         AND s.role IN ('owner', 'admin', 'manager')
    )
    AND created_by IN (
      SELECT s.id FROM public.staff s
       WHERE s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
    AND reviewee_id IN (
      SELECT s.id FROM public.staff s
       WHERE s.business_id = performance_reviews.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
  );

CREATE OR REPLACE FUNCTION public.acknowledge_performance_review(
  p_review_id UUID,
  p_comments TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_review public.performance_reviews%ROWTYPE;
  v_actor_id UUID;
  v_actor_count INTEGER;
BEGIN
  SELECT * INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'REVIEW_NOT_FOUND');
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_review.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT s.id INTO v_actor_id
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_review.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF v_actor_id IS DISTINCT FROM v_review.reviewee_id THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  IF v_review.reviewee_acknowledged THEN
    RETURN jsonb_build_object('ok', true, 'idempotent', true, 'review_id', p_review_id);
  END IF;
  IF v_review.status <> 'manager_review' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'REVIEW_NOT_READY_FOR_ACKNOWLEDGEMENT');
  END IF;

  UPDATE public.performance_reviews
     SET reviewee_acknowledged = true,
         reviewee_comments = NULLIF(BTRIM(p_comments), ''),
         reviewee_signed_at = NOW(),
         status = 'completed',
         updated_at = NOW()
   WHERE id = p_review_id;

  RETURN jsonb_build_object('ok', true, 'review_id', p_review_id, 'status', 'completed');
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'acknowledge_performance_review failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'REVIEW_ACKNOWLEDGEMENT_FAILED');
END;
$$;

REVOKE ALL ON FUNCTION public.acknowledge_performance_review(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.acknowledge_performance_review(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_performance_review(p_review_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_review public.performance_reviews%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_actor_count INTEGER;
BEGIN
  SELECT * INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'REVIEW_NOT_FOUND');
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_review.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT s.* INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_review.business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF NOT FOUND OR v_actor.role NOT IN ('owner', 'admin', 'manager')
     OR (v_actor.id NOT IN (v_review.reviewer_id, v_review.created_by)
         AND v_actor.role NOT IN ('owner', 'admin')) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  IF v_review.status = 'completed' OR v_review.reviewee_acknowledged THEN
    RETURN jsonb_build_object('ok', false, 'error', 'COMPLETED_REVIEW_CANNOT_BE_CANCELLED');
  END IF;
  IF v_review.status = 'cancelled' THEN
    RETURN jsonb_build_object('ok', true, 'idempotent', true, 'review_id', p_review_id);
  END IF;

  UPDATE public.performance_reviews
     SET status = 'cancelled',
         updated_at = NOW()
   WHERE id = p_review_id;

  RETURN jsonb_build_object('ok', true, 'review_id', p_review_id, 'status', 'cancelled');
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'cancel_performance_review failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'REVIEW_CANCELLATION_FAILED');
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_performance_review(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_performance_review(UUID) TO authenticated;
