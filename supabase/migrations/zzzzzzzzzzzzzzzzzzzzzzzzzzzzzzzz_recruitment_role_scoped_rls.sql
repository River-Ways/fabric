-- Recruitment authorization closure.
-- Candidate applications contain personal data. Business membership alone is
-- not sufficient authority to read or mutate candidate records.
BEGIN;

DROP POLICY IF EXISTS "Staff access recruitment_stages" ON public.recruitment_stages;
DROP POLICY IF EXISTS "Staff access job_postings" ON public.job_postings;
DROP POLICY IF EXISTS "Staff access job_applications" ON public.job_applications;

CREATE POLICY recruitment_stages_select_members
ON public.recruitment_stages FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = recruitment_stages.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
));

CREATE POLICY recruitment_stages_insert_managers
ON public.recruitment_stages FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = recruitment_stages.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY recruitment_stages_update_managers
ON public.recruitment_stages FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = recruitment_stages.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = recruitment_stages.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY recruitment_stages_delete_managers
ON public.recruitment_stages FOR DELETE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = recruitment_stages.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY job_postings_select_members
ON public.job_postings FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = job_postings.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
));

CREATE POLICY job_postings_insert_managers
ON public.job_postings FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = job_postings.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY job_postings_update_managers
ON public.job_postings FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = job_postings.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = job_postings.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY job_postings_delete_managers
ON public.job_postings FOR DELETE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = job_postings.business_id
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

-- Candidate PII (email, phone, CV, cover letter, LinkedIn) is visible only
-- to owner/admin/manager in the job's business. The UI's disabled controls
-- are not an authorization boundary.
CREATE POLICY job_applications_select_managers
ON public.job_applications FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1
  FROM public.job_postings jp
  JOIN public.staff s ON s.business_id = jp.business_id
  WHERE jp.id = job_applications.job_id
    AND s.user_id = auth.uid()
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

CREATE POLICY job_applications_insert_managers
ON public.job_applications FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1
  FROM public.job_postings jp
  JOIN public.staff s ON s.business_id = jp.business_id
  WHERE jp.id = job_applications.job_id
    AND s.user_id = auth.uid()
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
    AND (
      job_applications.stage_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.recruitment_stages rs
        WHERE rs.id = job_applications.stage_id
          AND rs.business_id = jp.business_id
      )
    )
));

CREATE POLICY job_applications_update_managers
ON public.job_applications FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1
  FROM public.job_postings jp
  JOIN public.staff s ON s.business_id = jp.business_id
  WHERE jp.id = job_applications.job_id
    AND s.user_id = auth.uid()
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
))
WITH CHECK (EXISTS (
  SELECT 1
  FROM public.job_postings jp
  JOIN public.staff s ON s.business_id = jp.business_id
  WHERE jp.id = job_applications.job_id
    AND s.user_id = auth.uid()
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
    AND (
      job_applications.stage_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.recruitment_stages rs
        WHERE rs.id = job_applications.stage_id
          AND rs.business_id = jp.business_id
      )
    )
));

CREATE POLICY job_applications_delete_managers
ON public.job_applications FOR DELETE TO authenticated
USING (EXISTS (
  SELECT 1
  FROM public.job_postings jp
  JOIN public.staff s ON s.business_id = jp.business_id
  WHERE jp.id = job_applications.job_id
    AND s.user_id = auth.uid()
    AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
    AND s.role IN ('owner', 'admin', 'manager')
));

-- Prevent a manager who belongs to multiple businesses from moving a posting,
-- stage, or candidate application between otherwise authorized businesses.
CREATE OR REPLACE FUNCTION public.guard_recruitment_posting_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor_count integer;
  v_actor_id uuid;
BEGIN
  IF COALESCE(auth.role(), '') = 'service_role' THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.business_id IS DISTINCT FROM OLD.business_id
       OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
      RAISE EXCEPTION 'Recruitment posting tenant and creator are immutable'
        USING ERRCODE = '23514';
    END IF;
  ELSE
    IF auth.uid() IS NULL THEN
      RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin', 'manager');
    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'Recruitment posting creator must be the active manager in its business'
        USING ERRCODE = '42501';
    END IF;

    SELECT s.id INTO v_actor_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.active, true) AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin', 'manager');

    IF NEW.created_by IS DISTINCT FROM v_actor_id THEN
      RAISE EXCEPTION 'Recruitment posting creator must be the active manager in its business'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_recruitment_stage_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.business_id IS DISTINCT FROM OLD.business_id THEN
    RAISE EXCEPTION 'Recruitment stage business is immutable' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_recruitment_application_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF COALESCE(auth.role(), '') = 'service_role' THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.job_id IS DISTINCT FROM OLD.job_id THEN
    RAISE EXCEPTION 'A candidate application cannot be moved to another job'
      USING ERRCODE = '23514';
  END IF;

  SELECT jp.business_id INTO v_business_id
  FROM public.job_postings jp
  WHERE jp.id = NEW.job_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Recruitment job not found' USING ERRCODE = '23503';
  END IF;

  IF NEW.stage_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.recruitment_stages rs
    WHERE rs.id = NEW.stage_id
      AND rs.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Recruitment stage must belong to the application job business'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_recruitment_posting_scope ON public.job_postings;
CREATE TRIGGER guard_recruitment_posting_scope
BEFORE INSERT OR UPDATE ON public.job_postings
FOR EACH ROW EXECUTE FUNCTION public.guard_recruitment_posting_scope();

DROP TRIGGER IF EXISTS guard_recruitment_stage_scope ON public.recruitment_stages;
CREATE TRIGGER guard_recruitment_stage_scope
BEFORE UPDATE ON public.recruitment_stages
FOR EACH ROW EXECUTE FUNCTION public.guard_recruitment_stage_scope();

DROP TRIGGER IF EXISTS guard_recruitment_application_scope ON public.job_applications;
CREATE TRIGGER guard_recruitment_application_scope
BEFORE INSERT OR UPDATE ON public.job_applications
FOR EACH ROW EXECUTE FUNCTION public.guard_recruitment_application_scope();

REVOKE ALL ON FUNCTION public.guard_recruitment_posting_scope() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_recruitment_stage_scope() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_recruitment_application_scope() FROM PUBLIC, anon, authenticated;

COMMIT;
