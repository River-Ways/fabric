-- Recruitment is an HR-controlled workflow. The legacy business-member
-- FOR ALL policies exposed candidate PII and let any employee rewrite postings
-- or applicant stages/status.

ALTER TABLE public.recruitment_stages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.job_postings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.job_applications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Staff access recruitment_stages" ON public.recruitment_stages;
DROP POLICY IF EXISTS "Staff access job_postings" ON public.job_postings;
DROP POLICY IF EXISTS "Staff access job_applications" ON public.job_applications;

CREATE OR REPLACE FUNCTION public.can_read_recruitment_business(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.business_id = p_business_id
      AND s.user_id = auth.uid()
      AND COALESCE(s.active, TRUE) = TRUE
      AND COALESCE(s.is_active, TRUE) = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.can_manage_recruitment(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.business_id = p_business_id
      AND s.user_id = auth.uid()
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, TRUE) = TRUE
      AND COALESCE(s.is_active, TRUE) = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.can_read_job_application(p_job_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.job_postings p
    JOIN public.staff s ON s.business_id = p.business_id
    WHERE p.id = p_job_id
      AND s.user_id = auth.uid()
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, TRUE) = TRUE
      AND COALESCE(s.is_active, TRUE) = TRUE
  );
$$;

REVOKE ALL ON FUNCTION public.can_read_recruitment_business(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_manage_recruitment(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_job_application(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_recruitment_business(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_manage_recruitment(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_job_application(UUID) TO authenticated;

CREATE POLICY recruitment_stages_select_business_member
  ON public.recruitment_stages FOR SELECT
  USING (public.can_read_recruitment_business(business_id));
CREATE POLICY job_postings_select_business_member
  ON public.job_postings FOR SELECT
  USING (public.can_read_recruitment_business(business_id));
CREATE POLICY job_applications_select_recruitment_manager
  ON public.job_applications FOR SELECT
  USING (public.can_read_job_application(job_id));

REVOKE INSERT, UPDATE, DELETE ON public.recruitment_stages FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.job_postings FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.job_applications FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.recruitment_stages TO authenticated;
GRANT SELECT ON public.job_postings TO authenticated;
GRANT SELECT ON public.job_applications TO authenticated;

CREATE TABLE IF NOT EXISTS public.job_posting_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  posting_id UUID NOT NULL,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  action TEXT NOT NULL CHECK (action IN ('created', 'updated', 'status_changed', 'deleted')),
  before_state JSONB,
  after_state JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS public.job_application_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  application_id UUID NOT NULL,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  action TEXT NOT NULL CHECK (action = 'status_changed'),
  before_state JSONB,
  after_state JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.job_posting_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.job_application_actions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.job_posting_actions FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.job_application_actions FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.save_job_posting(
  p_business_id UUID,
  p_posting_id UUID,
  p_title TEXT,
  p_department TEXT,
  p_location TEXT,
  p_employment_type TEXT,
  p_description TEXT,
  p_requirements TEXT,
  p_salary_range TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_posting public.job_postings%ROWTYPE;
  v_before JSONB;
  v_action TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner, admin or manager may manage job postings'
      USING ERRCODE = '42501';
  END IF;
  IF length(btrim(COALESCE(p_title, ''))) NOT BETWEEN 3 AND 160
     OR p_employment_type IS NULL OR p_employment_type NOT IN ('full_time', 'part_time', 'contract', 'internship')
     OR length(COALESCE(p_department, '')) > 120
     OR length(COALESCE(p_location, '')) > 160
     OR length(COALESCE(p_description, '')) > 12000
     OR length(COALESCE(p_requirements, '')) > 12000
     OR length(COALESCE(p_salary_range, '')) > 120 THEN
    RAISE EXCEPTION 'Job posting fields are invalid or exceed their limits'
      USING ERRCODE = '22023';
  END IF;

  IF p_posting_id IS NULL THEN
    INSERT INTO public.job_postings (
      business_id, title, department, location, employment_type,
      description, requirements, salary_range, status, created_by
    ) VALUES (
      p_business_id, btrim(p_title), NULLIF(btrim(p_department), ''),
      NULLIF(btrim(p_location), ''), p_employment_type,
      NULLIF(btrim(p_description), ''), NULLIF(btrim(p_requirements), ''),
      NULLIF(btrim(p_salary_range), ''), 'draft', v_actor.id
    ) RETURNING * INTO v_posting;
    v_action := 'created';
  ELSE
    SELECT p.* INTO v_posting
    FROM public.job_postings p
    WHERE p.id = p_posting_id AND p.business_id = p_business_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Job posting not found in the selected business' USING ERRCODE = 'P0002';
    END IF;
    IF v_posting.status = 'filled' THEN
      RAISE EXCEPTION 'Filled job postings are locked' USING ERRCODE = '42501';
    END IF;
    v_before := to_jsonb(v_posting);
    UPDATE public.job_postings
    SET title = btrim(p_title),
        department = NULLIF(btrim(p_department), ''),
        location = NULLIF(btrim(p_location), ''),
        employment_type = p_employment_type,
        description = NULLIF(btrim(p_description), ''),
        requirements = NULLIF(btrim(p_requirements), ''),
        salary_range = NULLIF(btrim(p_salary_range), '')
    WHERE id = v_posting.id
    RETURNING * INTO v_posting;
    v_action := 'updated';
  END IF;

  INSERT INTO public.job_posting_actions (
    posting_id, business_id, actor_id, action, before_state, after_state
  ) VALUES (
    v_posting.id, p_business_id, v_actor.id, v_action, v_before, to_jsonb(v_posting)
  );
  RETURN v_posting.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_job_posting(
  p_business_id UUID,
  p_posting_id UUID,
  p_next_status TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_posting public.job_postings%ROWTYPE;
  v_before JSONB;
BEGIN
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner, admin or manager may transition job postings'
      USING ERRCODE = '42501';
  END IF;
  IF p_next_status IS NULL OR p_next_status NOT IN ('open', 'closed', 'filled') THEN
    RAISE EXCEPTION 'Unsupported job posting status' USING ERRCODE = '22023';
  END IF;

  SELECT p.* INTO v_posting
  FROM public.job_postings p
  WHERE p.id = p_posting_id AND p.business_id = p_business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Job posting not found in the selected business' USING ERRCODE = 'P0002';
  END IF;
  IF v_posting.status = p_next_status THEN RETURN v_posting.id; END IF;

  IF p_next_status = 'open' THEN
    IF v_posting.status NOT IN ('draft', 'closed')
       OR length(btrim(COALESCE(v_posting.description, ''))) < 20 THEN
      RAISE EXCEPTION 'Only a complete draft or closed posting can be published'
        USING ERRCODE = '42501';
    END IF;
  ELSIF p_next_status = 'closed' THEN
    IF v_posting.status <> 'open' THEN
      RAISE EXCEPTION 'Only an open posting can be closed' USING ERRCODE = '42501';
    END IF;
  ELSIF p_next_status = 'filled' THEN
    IF v_posting.status NOT IN ('open', 'closed') OR NOT EXISTS (
      SELECT 1 FROM public.job_applications a
      WHERE a.job_id = v_posting.id AND a.status = 'hired'
    ) THEN
      RAISE EXCEPTION 'A posting can be marked filled only after a candidate is hired'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  v_before := to_jsonb(v_posting);
  UPDATE public.job_postings SET status = p_next_status
  WHERE id = v_posting.id
  RETURNING * INTO v_posting;
  INSERT INTO public.job_posting_actions (
    posting_id, business_id, actor_id, action, before_state, after_state
  ) VALUES (
    v_posting.id, p_business_id, v_actor.id, 'status_changed', v_before, to_jsonb(v_posting)
  );
  RETURN v_posting.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_job_posting(
  p_business_id UUID,
  p_posting_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_posting public.job_postings%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner or admin may delete a job posting'
      USING ERRCODE = '42501';
  END IF;
  SELECT p.* INTO v_posting
  FROM public.job_postings p
  WHERE p.id = p_posting_id AND p.business_id = p_business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Job posting not found in the selected business' USING ERRCODE = 'P0002';
  END IF;
  IF v_posting.status NOT IN ('draft', 'closed') THEN
    RAISE EXCEPTION 'Only draft or closed postings can be deleted' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.job_applications a WHERE a.job_id = v_posting.id) THEN
    RAISE EXCEPTION 'A posting with candidate applications cannot be deleted; close it instead'
      USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.job_posting_actions (
    posting_id, business_id, actor_id, action, before_state
  ) VALUES (v_posting.id, p_business_id, v_actor.id, 'deleted', to_jsonb(v_posting));
  DELETE FROM public.job_postings WHERE id = v_posting.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_job_application_status(
  p_business_id UUID,
  p_application_id UUID,
  p_next_status TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_application public.job_applications%ROWTYPE;
  v_before JSONB;
  v_allowed BOOLEAN := FALSE;
BEGIN
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner', 'admin', 'manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner, admin or manager may update applicant status'
      USING ERRCODE = '42501';
  END IF;
  IF p_next_status IS NULL OR p_next_status NOT IN ('new', 'screening', 'interview', 'offer', 'hired', 'rejected') THEN
    RAISE EXCEPTION 'Unsupported applicant status' USING ERRCODE = '22023';
  END IF;

  SELECT a.* INTO v_application
  FROM public.job_applications a
  JOIN public.job_postings p ON p.id = a.job_id
  WHERE a.id = p_application_id AND p.business_id = p_business_id
  FOR UPDATE OF a;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Applicant not found in the selected business' USING ERRCODE = 'P0002';
  END IF;
  IF v_application.status = p_next_status THEN RETURN v_application.id; END IF;

  v_allowed := CASE v_application.status
    WHEN 'new' THEN p_next_status IN ('screening', 'rejected')
    WHEN 'screening' THEN p_next_status IN ('interview', 'rejected')
    WHEN 'interview' THEN p_next_status IN ('offer', 'rejected')
    WHEN 'offer' THEN p_next_status IN ('hired', 'rejected')
    ELSE FALSE
  END;
  IF NOT v_allowed THEN
    RAISE EXCEPTION 'Applicant status transition from % to % is not allowed',
      v_application.status, p_next_status USING ERRCODE = '42501';
  END IF;

  v_before := to_jsonb(v_application);
  UPDATE public.job_applications SET status = p_next_status
  WHERE id = v_application.id
  RETURNING * INTO v_application;
  INSERT INTO public.job_application_actions (
    application_id, business_id, actor_id, action, before_state, after_state
  ) VALUES (
    v_application.id, p_business_id, v_actor.id, 'status_changed', v_before, to_jsonb(v_application)
  );
  RETURN v_application.id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_job_posting(UUID, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.transition_job_posting(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_job_posting(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_job_application_status(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_job_posting(UUID, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_job_posting(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_job_posting(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_job_application_status(UUID, UUID, TEXT) TO authenticated;
