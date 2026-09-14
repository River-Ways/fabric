CREATE OR REPLACE FUNCTION public.cascade_board_objective(
  p_resolution_id uuid,
  p_title text,
  p_scope text DEFAULT 'company',
  p_department_id uuid DEFAULT NULL,
  p_owner_id uuid DEFAULT NULL,
  p_parent_objective_id uuid DEFAULT NULL,
  p_period_start date DEFAULT NULL,
  p_period_end date DEFAULT NULL,
  p_due_date date DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_resolution public.board_resolutions;
  v_objective_id uuid;
BEGIN
  SELECT * INTO v_resolution FROM public.board_resolutions WHERE id=p_resolution_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Resolution not found.' USING ERRCODE='P0002'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id=v_resolution.business_id AND cs.role IN ('owner','admin')) THEN
    RAISE EXCEPTION 'Only an owner or admin can cascade board objectives.' USING ERRCODE='42501';
  END IF;
  IF v_resolution.status <> 'approved' THEN RAISE EXCEPTION 'Only approved resolutions can cascade into objectives.' USING ERRCODE='22023'; END IF;
  IF p_scope NOT IN ('company','department','team','individual') THEN RAISE EXCEPTION 'Invalid scope.' USING ERRCODE='22023'; END IF;
  IF p_department_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.departments d WHERE d.id=p_department_id AND d.business_id=v_resolution.business_id) THEN
    RAISE EXCEPTION 'Invalid department.' USING ERRCODE='42501';
  END IF;
  IF p_owner_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id=p_owner_id AND s.business_id=v_resolution.business_id AND COALESCE(s.is_active,s.active,true)) THEN
    RAISE EXCEPTION 'Invalid objective owner.' USING ERRCODE='42501';
  END IF;
  IF p_parent_objective_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.strategic_objectives o WHERE o.id=p_parent_objective_id AND o.business_id=v_resolution.business_id) THEN
    RAISE EXCEPTION 'Invalid parent objective.' USING ERRCODE='42501';
  END IF;
  INSERT INTO public.strategic_objectives (business_id,level,title,description,parent_id,scope,department_id,owner_id,period_start,period_end,due_date,board_resolution_id,status)
  VALUES (v_resolution.business_id,'objective',p_title,v_resolution.description,p_parent_objective_id,p_scope,p_department_id,p_owner_id,p_period_start,p_period_end,p_due_date,p_resolution_id,'active')
  RETURNING id INTO v_objective_id;
  UPDATE public.board_resolutions SET implemented_at=now() WHERE id=p_resolution_id AND implemented_at IS NULL;
  RETURN v_objective_id;
END;
$function$;
