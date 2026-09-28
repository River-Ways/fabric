CREATE TABLE IF NOT EXISTS public.project_templates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT,
  tasks JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT project_templates_tasks_array CHECK (jsonb_typeof(tasks) = 'array')
);

CREATE INDEX IF NOT EXISTS idx_project_templates_business
  ON public.project_templates(business_id, created_at DESC);

ALTER TABLE public.project_templates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Project templates same business" ON public.project_templates;
CREATE POLICY "Project templates same business"
  ON public.project_templates
  FOR ALL
  TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()))
  WITH CHECK (business_id IN (SELECT business_id FROM public.get_current_staff()));

CREATE OR REPLACE FUNCTION public.create_project_from_template(
  p_business_id UUID,
  p_template_id UUID,
  p_project_name TEXT,
  p_description TEXT DEFAULT NULL,
  p_owner_id UUID DEFAULT NULL,
  p_due_date DATE DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_actor_business UUID;
  v_template public.project_templates%ROWTYPE;
  v_project_id UUID;
  v_task JSONB;
BEGIN
  SELECT business_id INTO v_actor_business
  FROM public.get_current_staff()
  WHERE business_id = p_business_id
  LIMIT 1;

  IF v_actor_business IS NULL THEN
    RAISE EXCEPTION 'Not authorized for this business';
  END IF;

  SELECT * INTO v_template
  FROM public.project_templates
  WHERE id = p_template_id
    AND business_id = p_business_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Project template not found';
  END IF;

  INSERT INTO public.projects (business_id, name, description, status, owner_id, due_date)
  VALUES (p_business_id, p_project_name, p_description, 'active', p_owner_id, p_due_date)
  RETURNING id INTO v_project_id;

  FOR v_task IN SELECT value FROM jsonb_array_elements(v_template.tasks)
  LOOP
    INSERT INTO public.tasks (
      business_id, project_id, title, description, status, priority,
      assignee_id, due_date, estimated_hours, created_by
    )
    VALUES (
      p_business_id,
      v_project_id,
      COALESCE(NULLIF(v_task->>'title', ''), 'Template task'),
      NULLIF(v_task->>'description', ''),
      'todo',
      CASE
        WHEN v_task->>'priority' IN ('low','medium','high','urgent') THEN v_task->>'priority'
        ELSE 'medium'
      END,
      NULLIF(v_task->>'assignee_id', '')::UUID,
      CASE
        WHEN NULLIF(v_task->>'due_offset_days', '') IS NOT NULL
          THEN COALESCE(p_due_date, CURRENT_DATE) + (NULLIF(v_task->>'due_offset_days',''))::INTEGER
        ELSE NULL
      END,
      NULLIF(v_task->>'estimated_hours', '')::NUMERIC,
      auth.uid()
    );
  END LOOP;

  RETURN v_project_id;
END;
$$;

GRANT SELECT, INSERT, UPDATE, DELETE ON public.project_templates TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_project_from_template(UUID, UUID, TEXT, TEXT, UUID, DATE) TO authenticated;

DROP TRIGGER IF EXISTS project_templates_updated_at ON public.project_templates;
CREATE TRIGGER project_templates_updated_at
  BEFORE UPDATE ON public.project_templates
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();