-- Performance reviews contain sensitive evaluations and compensation context.
-- Remove self-service and business-wide direct-write policies; all changes are
-- performed by audited, role-checked RPCs.

ALTER TABLE public.performance_reviews
  ADD COLUMN IF NOT EXISTS staff_id UUID REFERENCES public.staff(id) ON DELETE CASCADE;

UPDATE public.performance_reviews
SET staff_id = reviewee_id
WHERE staff_id IS NULL AND reviewee_id IS NOT NULL;

ALTER TABLE public.performance_reviews
  ALTER COLUMN staff_id SET NOT NULL;
DO $performance_review_staff_fk$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.performance_reviews'::regclass
      AND conname = 'performance_reviews_staff_id_fkey'
  ) THEN
    ALTER TABLE public.performance_reviews
      ADD CONSTRAINT performance_reviews_staff_id_fkey
      FOREIGN KEY (staff_id) REFERENCES public.staff(id) ON DELETE CASCADE;
  END IF;
END
$performance_review_staff_fk$;
ALTER TABLE public.performance_reviews ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.enforce_performance_review_tenant()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_staff_business UUID;
  v_reviewer_business UUID;
BEGIN
  IF NEW.staff_id IS NULL THEN NEW.staff_id := NEW.reviewee_id; END IF;
  IF NEW.reviewee_id IS NULL THEN NEW.reviewee_id := NEW.staff_id; END IF;
  IF NEW.staff_id IS NULL OR NEW.reviewee_id IS NULL OR NEW.staff_id <> NEW.reviewee_id THEN
    RAISE EXCEPTION 'Performance review must identify one consistent reviewee'
      USING ERRCODE = '23514';
  END IF;

  SELECT s.business_id INTO v_staff_business
  FROM public.staff s WHERE s.id = NEW.staff_id;
  SELECT s.business_id INTO v_reviewer_business
  FROM public.staff s WHERE s.id = NEW.reviewer_id;

  IF v_staff_business IS NULL OR v_reviewer_business IS NULL THEN
    RAISE EXCEPTION 'Performance review staff and reviewer must exist'
      USING ERRCODE = '23503';
  END IF;
  IF NEW.business_id IS NULL THEN NEW.business_id := v_staff_business; END IF;
  IF NEW.business_id <> v_staff_business OR NEW.business_id <> v_reviewer_business THEN
    RAISE EXCEPTION 'Performance review staff and reviewer must belong to the same business'
      USING ERRCODE = '23514';
  END IF;

  -- Keep the legacy appraisal screen and canonical review model in sync.
  IF NEW.rating_overall IS NOT NULL THEN
    NEW.overall_rating := NEW.rating_overall;
  ELSIF NEW.overall_rating IS NOT NULL THEN
    NEW.rating_overall := NEW.overall_rating;
  END IF;
  IF NEW.improvements IS NOT NULL THEN
    NEW.areas_for_improvement := NEW.improvements;
  ELSIF NEW.areas_for_improvement IS NOT NULL THEN
    NEW.improvements := NEW.areas_for_improvement;
  END IF;
  NEW.ratings := COALESCE(NEW.ratings, '{}'::JSONB) || jsonb_strip_nulls(jsonb_build_object(
    'overall', NEW.rating_overall,
    'quality', NEW.rating_quality,
    'productivity', NEW.rating_productivity,
    'communication', NEW.rating_communication,
    'teamwork', NEW.rating_teamwork
  ));
  NEW.goals := NULLIF(concat_ws(E'\n\n',
    CASE WHEN NEW.goals_achieved IS NOT NULL THEN 'Achieved: ' || NEW.goals_achieved END,
    CASE WHEN NEW.goals_next_period IS NOT NULL THEN 'Next period: ' || NEW.goals_next_period END
  ), '');
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.enforce_performance_review_tenant() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_enforce_performance_review_tenant ON public.performance_reviews;
CREATE TRIGGER trg_enforce_performance_review_tenant
  BEFORE INSERT OR UPDATE OF business_id, staff_id, reviewee_id, reviewer_id
  ON public.performance_reviews
  FOR EACH ROW EXECUTE FUNCTION public.enforce_performance_review_tenant();

CREATE TABLE IF NOT EXISTS public.performance_review_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  review_id UUID NOT NULL,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  action TEXT NOT NULL CHECK (action IN ('created', 'updated', 'deleted')),
  before_state JSONB,
  after_state JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.performance_review_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.performance_review_history FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.can_read_performance_review(
  p_business_id UUID,
  p_staff_id UUID,
  p_reviewer_id UUID
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.staff subject
    WHERE subject.id = p_staff_id
      AND subject.business_id = p_business_id
      AND (
        subject.user_id = auth.uid()
        OR EXISTS (
          SELECT 1
          FROM public.staff reviewer
          WHERE reviewer.id = p_reviewer_id
            AND reviewer.business_id = p_business_id
            AND reviewer.user_id = auth.uid()
        )
        OR EXISTS (
          SELECT 1
          FROM public.staff manager
          WHERE manager.business_id = p_business_id
            AND manager.user_id = auth.uid()
            AND manager.role IN ('owner', 'admin', 'manager')
            AND COALESCE(manager.active, TRUE) = TRUE
            AND COALESCE(manager.is_active, TRUE) = TRUE
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.can_read_performance_review(UUID, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_performance_review(UUID, UUID, UUID) TO authenticated;

DROP POLICY IF EXISTS "Staff access own performance" ON public.performance_reviews;
DROP POLICY IF EXISTS "Reviews manage" ON public.performance_reviews;
DROP POLICY IF EXISTS "Reviews view" ON public.performance_reviews;
CREATE POLICY performance_reviews_select_self_or_manager
  ON public.performance_reviews FOR SELECT
  USING (public.can_read_performance_review(business_id, staff_id, reviewer_id));

REVOKE INSERT, UPDATE, DELETE ON public.performance_reviews FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.performance_reviews TO authenticated;

CREATE OR REPLACE FUNCTION public.save_performance_review(
  p_business_id UUID,
  p_review_id UUID,
  p_staff_id UUID,
  p_review_period TEXT,
  p_rating_overall NUMERIC,
  p_rating_quality NUMERIC,
  p_rating_productivity NUMERIC,
  p_rating_communication NUMERIC,
  p_rating_teamwork NUMERIC,
  p_goals_achieved TEXT,
  p_goals_next_period TEXT,
  p_strengths TEXT,
  p_improvements TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_review public.performance_reviews%ROWTYPE;
  v_before JSONB;
  v_action TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner, admin or manager may manage performance reviews'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_target
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE;
  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Reviewee must be an active member of the selected business'
      USING ERRCODE = '42501';
  END IF;
  IF v_target.id = v_actor.id THEN
    RAISE EXCEPTION 'A reviewer cannot author their own performance review'
      USING ERRCODE = '42501';
  END IF;

  IF p_rating_overall IS NULL OR p_rating_quality IS NULL
     OR p_rating_productivity IS NULL OR p_rating_communication IS NULL
     OR p_rating_teamwork IS NULL
     OR p_rating_overall NOT BETWEEN 1 AND 5
     OR p_rating_quality NOT BETWEEN 1 AND 5
     OR p_rating_productivity NOT BETWEEN 1 AND 5
     OR p_rating_communication NOT BETWEEN 1 AND 5
     OR p_rating_teamwork NOT BETWEEN 1 AND 5
     OR p_rating_overall * 2 <> TRUNC(p_rating_overall * 2)
     OR p_rating_quality * 2 <> TRUNC(p_rating_quality * 2)
     OR p_rating_productivity * 2 <> TRUNC(p_rating_productivity * 2)
     OR p_rating_communication * 2 <> TRUNC(p_rating_communication * 2)
     OR p_rating_teamwork * 2 <> TRUNC(p_rating_teamwork * 2) THEN
    RAISE EXCEPTION 'Ratings must be between 1 and 5 in half-point increments'
      USING ERRCODE = '22023';
  END IF;
  IF length(btrim(COALESCE(p_review_period, ''))) NOT BETWEEN 3 AND 100
     OR length(COALESCE(p_goals_achieved, '')) > 5000
     OR length(COALESCE(p_goals_next_period, '')) > 5000
     OR length(COALESCE(p_strengths, '')) > 5000
     OR length(COALESCE(p_improvements, '')) > 5000 THEN
    RAISE EXCEPTION 'Review period or feedback text is invalid or too long'
      USING ERRCODE = '22023';
  END IF;

  IF p_review_id IS NULL THEN
    INSERT INTO public.performance_reviews (
      business_id, staff_id, reviewee_id, reviewer_id, review_period,
      rating_overall, rating_quality, rating_productivity, rating_communication,
      rating_teamwork, goals_achieved, goals_next_period, strengths, improvements, status
    ) VALUES (
      p_business_id, v_target.id, v_target.id, v_actor.id, btrim(p_review_period),
      p_rating_overall, p_rating_quality, p_rating_productivity, p_rating_communication,
      p_rating_teamwork, NULLIF(btrim(p_goals_achieved), ''),
      NULLIF(btrim(p_goals_next_period), ''), NULLIF(btrim(p_strengths), ''),
      NULLIF(btrim(p_improvements), ''), 'manager_review'
    ) RETURNING * INTO v_review;
    v_action := 'created';
  ELSE
    SELECT r.* INTO v_review
    FROM public.performance_reviews r
    WHERE r.id = p_review_id AND r.business_id = p_business_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Performance review not found in the selected business'
        USING ERRCODE = 'P0002';
    END IF;
    IF v_review.staff_id <> v_target.id THEN
      RAISE EXCEPTION 'A performance review cannot be reassigned to another employee'
        USING ERRCODE = '42501';
    END IF;
    IF v_review.status IN ('completed', 'cancelled') OR v_review.reviewee_acknowledged THEN
      RAISE EXCEPTION 'Completed or acknowledged reviews cannot be edited'
        USING ERRCODE = '42501';
    END IF;
    v_before := to_jsonb(v_review);
    UPDATE public.performance_reviews
    SET reviewer_id = v_actor.id,
        review_period = btrim(p_review_period),
        rating_overall = p_rating_overall,
        rating_quality = p_rating_quality,
        rating_productivity = p_rating_productivity,
        rating_communication = p_rating_communication,
        rating_teamwork = p_rating_teamwork,
        goals_achieved = NULLIF(btrim(p_goals_achieved), ''),
        goals_next_period = NULLIF(btrim(p_goals_next_period), ''),
        goals = NULL,
        strengths = NULLIF(btrim(p_strengths), ''),
        improvements = NULLIF(btrim(p_improvements), ''),
        areas_for_improvement = NULLIF(btrim(p_improvements), ''),
        updated_at = NOW()
    WHERE id = v_review.id
    RETURNING * INTO v_review;
    v_action := 'updated';
  END IF;

  INSERT INTO public.performance_review_history (
    review_id, business_id, staff_id, actor_id, action, before_state, after_state
  ) VALUES (
    v_review.id, p_business_id, v_target.id, v_actor.id, v_action, v_before, to_jsonb(v_review)
  );
  RETURN v_review.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_performance_review(
  p_business_id UUID,
  p_review_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_review public.performance_reviews%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin')
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner or admin may delete a performance review'
      USING ERRCODE = '42501';
  END IF;

  SELECT r.* INTO v_review
  FROM public.performance_reviews r
  WHERE r.id = p_review_id AND r.business_id = p_business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Performance review not found in the selected business'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_review.status = 'completed' OR v_review.reviewee_acknowledged THEN
    RAISE EXCEPTION 'Completed or acknowledged performance reviews cannot be deleted'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.performance_review_history (
    review_id, business_id, staff_id, actor_id, action, before_state
  ) VALUES (
    v_review.id, p_business_id, v_review.staff_id, v_actor.id, 'deleted', to_jsonb(v_review)
  );
  DELETE FROM public.performance_reviews WHERE id = v_review.id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_performance_review(UUID, UUID, UUID, TEXT, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_performance_review(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_performance_review(UUID, UUID, UUID, TEXT, NUMERIC, NUMERIC, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_performance_review(UUID, UUID) TO authenticated;
