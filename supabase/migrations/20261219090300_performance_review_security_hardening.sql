-- Security review hardening for the appraisal lifecycle.
--
-- Three defects found by attacking the branch rather than reading it:
--
-- 1. A finalised review could be DELETED, and performance_review_corrections
--    cascaded with it. Deletion is the most complete rewrite there is, and it
--    destroyed the audit trail that exists to survive exactly that.
-- 2. Two concurrent corrections both read the pre-state, so the second recorded
--    a false `from` and the history stopped being a chain. Same shape for
--    submit and sign-off, which read a status they then write.
-- 3. The correction ledger's FK allowed that cascade. It now RESTRICTs, so a
--    review carrying history cannot be removed even if the delete guard is
--    ever dropped.
--
-- Locks are taken with SELECT ... FOR UPDATE inside the governed RPCs, so the
-- read that decides the outcome and the write that records it cannot be
-- interleaved by another session.

CREATE OR REPLACE FUNCTION public.performance_review_block_finalised_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.status IS NOT NULL AND OLD.status IN ('completed', 'cancelled') THEN
    RAISE EXCEPTION
      'performance_reviews: review % is %; cancel or supersede it instead of deleting the record',
      OLD.id, OLD.status
      USING ERRCODE = '42501';
  END IF;

  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS performance_reviews_block_finalised_delete ON public.performance_reviews;
CREATE TRIGGER performance_reviews_block_finalised_delete
  BEFORE DELETE ON public.performance_reviews
  FOR EACH ROW
  EXECUTE FUNCTION public.performance_review_block_finalised_delete();

-- Belt and braces: even if the guard above is dropped, history cannot be
-- cascaded away by deleting its review.
DO $do$
BEGIN
  IF to_regclass('public.performance_review_corrections') IS NULL THEN
    RETURN;
  END IF;

  ALTER TABLE public.performance_review_corrections
    DROP CONSTRAINT IF EXISTS performance_review_corrections_review_id_fkey;
  ALTER TABLE public.performance_review_corrections
    ADD CONSTRAINT performance_review_corrections_review_id_fkey
    FOREIGN KEY (review_id) REFERENCES public.performance_reviews(id)
    ON DELETE RESTRICT;
END
$do$;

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
   WHERE id = p_review_id
   FOR UPDATE;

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
  SELECT id, business_id, staff_id, reviewer_id, status, reviewer_signed_at
    INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id
   FOR UPDATE;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'review % not found', p_review_id USING ERRCODE = '42501';
  END IF;

  SELECT s.id, s.role INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id
   LIMIT 1;

  -- A role is not enough: the subject cannot sign off their own appraisal even
  -- when their role would otherwise allow it.
  IF v_caller.id IS NOT NULL AND v_caller.id = v_review.staff_id THEN
    RAISE EXCEPTION 'the subject of a review cannot sign it off'
      USING ERRCODE = '42501';
  END IF;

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
   WHERE id = p_review_id
   FOR UPDATE;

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

  SELECT id, business_id, staff_id INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id
   FOR UPDATE;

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

  -- The role allows it; the conflict of interest does not. An owner who is the
  -- subject of a review cannot rewrite their own record.
  IF v_caller.id = v_review.staff_id THEN
    RAISE EXCEPTION 'a review cannot be corrected by its own subject'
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

-- An explicit order for the ledger. created_at is the transaction start time,
-- so concurrent corrections can share it; the audit trail needs to say which
-- correction came first, and "the third correction on this review" must be a
-- fact rather than an inference from timestamps.
ALTER TABLE public.performance_review_corrections
  ADD COLUMN IF NOT EXISTS seq BIGINT GENERATED ALWAYS AS IDENTITY;

-- ---------------------------------------------------------------------------
-- No client UPDATE path at all.
--
-- The immutability guard trusts a transaction-local flag that the governed RPCs
-- set after authorising the caller. Any role holding UPDATE could set that flag
-- itself and walk through the guard. Rather than depend on which schemas
-- PostgREST exposes (a dashboard setting, not a repository fact), remove the
-- privilege: drafts are edited through the RPC below, and every other write
-- already goes through a governed RPC.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.update_performance_review_draft(
  p_review_id UUID,
  p_changes JSONB
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller public.staff%ROWTYPE;
  v_review RECORD;
  v_key TEXT;
  v_set TEXT := '';
  v_value TEXT;
  v_after JSONB;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'not authenticated' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_review
    FROM public.performance_reviews
   WHERE id = p_review_id
   FOR UPDATE;

  IF v_review.id IS NULL THEN
    RAISE EXCEPTION 'performance review not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_caller
    FROM public.staff s
   WHERE s.user_id = (SELECT auth.uid())
     AND s.business_id = v_review.business_id;

  IF v_caller.id IS NULL THEN
    RAISE EXCEPTION 'you are not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF v_caller.id = v_review.staff_id THEN
    RAISE EXCEPTION 'the subject of a review cannot edit it'
      USING ERRCODE = '42501';
  END IF;

  IF NOT (v_caller.id = v_review.reviewer_id
          OR v_caller.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'only the reviewer or a manager may edit this review'
      USING ERRCODE = '42501';
  END IF;

  IF v_review.status NOT IN ('pending', 'self_review') THEN
    RAISE EXCEPTION 'review % is %; only a draft may be edited',
      v_review.id, v_review.status
      USING ERRCODE = '22023';
  END IF;

  IF p_changes IS NULL OR jsonb_typeof(p_changes) <> 'object' OR p_changes = '{}'::jsonb THEN
    RAISE EXCEPTION 'nothing to update' USING ERRCODE = '22023';
  END IF;

  FOR v_key IN SELECT jsonb_object_keys(p_changes) LOOP
    IF v_key NOT IN (
      'rating_overall', 'rating_quality', 'rating_productivity',
      'rating_communication', 'rating_teamwork',
      'strengths', 'areas_for_improvement', 'improvements',
      'goals', 'goals_achieved', 'goals_next_period', 'development_plan',
      'review_period'
    ) THEN
      RAISE EXCEPTION 'field % cannot be edited', v_key USING ERRCODE = '22023';
    END IF;
  END LOOP;

  FOR v_key, v_value IN
    SELECT key, NULLIF(value #>> '{}', '')
      FROM jsonb_each(p_changes)
  LOOP
    v_set := v_set || format('%I = %L, ', v_key, v_value);
  END LOOP;

  PERFORM set_config('app.performance_review_correction', 'on', true);
  EXECUTE 'UPDATE public.performance_reviews SET ' || left(v_set, -2)
          || ' WHERE id = $1' USING p_review_id;
  PERFORM set_config('app.performance_review_correction', '', true);

  SELECT to_jsonb(r) INTO v_after FROM public.performance_reviews r WHERE r.id = p_review_id;
  RETURN v_after;
END;
$$;

REVOKE ALL ON FUNCTION public.update_performance_review_draft(UUID, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_performance_review_draft(UUID, JSONB) TO authenticated;

-- The privilege itself is revoked in
-- zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_performance_review_privilege_closure.sql.
-- A REVOKE here would not hold: 998_create_all_missing_tables.sql sorts AFTER
-- this file and re-grants arwd on every table in public.
