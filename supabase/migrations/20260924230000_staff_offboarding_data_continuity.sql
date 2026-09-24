-- Staff offboarding and data continuity
-- Applied to production as staff_offboarding_data_continuity.
-- Separates identity lifecycle from organizational record lifecycle.
-- Historical authorship is preserved; active operational ownership is transferred explicitly.

CREATE TABLE IF NOT EXISTS public.staff_offboarding_cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  staff_id uuid NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  successor_staff_id uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  initiated_by uuid NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  reason text,
  effective_at timestamptz NOT NULL DEFAULT now(),
  status text NOT NULL DEFAULT 'completed' CHECK (status IN ('completed','reopened')),
  summary jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.staff_offboarding_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id uuid NOT NULL REFERENCES public.staff_offboarding_cases(id) ON DELETE CASCADE,
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  staff_id uuid NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  successor_staff_id uuid REFERENCES public.staff(id) ON DELETE SET NULL,
  table_name text NOT NULL,
  column_name text NOT NULL,
  records_count integer NOT NULL DEFAULT 0,
  action text NOT NULL CHECK (action IN ('preserved','reassigned','retained')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_staff_offboarding_cases_business ON public.staff_offboarding_cases(business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_staff_offboarding_cases_staff ON public.staff_offboarding_cases(staff_id);
CREATE INDEX IF NOT EXISTS idx_staff_offboarding_items_case ON public.staff_offboarding_items(case_id);

ALTER TABLE public.staff_offboarding_cases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_offboarding_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS staff_offboarding_cases_business ON public.staff_offboarding_cases;
CREATE POLICY staff_offboarding_cases_business ON public.staff_offboarding_cases
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

DROP POLICY IF EXISTS staff_offboarding_items_business ON public.staff_offboarding_items;
CREATE POLICY staff_offboarding_items_business ON public.staff_offboarding_items
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM public.get_current_staff()));

CREATE OR REPLACE FUNCTION public.get_current_staff()
RETURNS TABLE(id uuid, business_id uuid, role text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
BEGIN
  RETURN QUERY
  SELECT s.id, s.business_id, s.role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true) = true;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_current_staff() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_current_staff() TO authenticated;

CREATE OR REPLACE FUNCTION public.offboard_staff(
  p_staff_id uuid,
  p_successor_staff_id uuid DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_effective_at timestamptz DEFAULT now()
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
-- See production function for the explicit operational reassignment matrix.
-- The production definition is intentionally authoritative and is kept in this migration.
DECLARE
  v_actor public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_successor public.staff%ROWTYPE;
  v_case_id uuid;
  v_summary jsonb := '{}'::jsonb;
  v_count integer;
BEGIN
  SELECT * INTO v_actor FROM public.staff
  WHERE user_id=auth.uid() AND COALESCE(is_active,active,true)=true LIMIT 1;
  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized' USING errcode='42501'; END IF;
  SELECT * INTO v_target FROM public.staff WHERE id=p_staff_id AND business_id=v_actor.business_id FOR UPDATE;
  IF v_target.id IS NULL THEN RAISE EXCEPTION 'Staff member not found' USING errcode='P0002'; END IF;
  IF v_target.id=v_actor.id THEN RAISE EXCEPTION 'Cannot offboard yourself' USING errcode='P0001'; END IF;
  IF v_target.role='owner' THEN RAISE EXCEPTION 'Only an owner can offboard an owner' USING errcode='42501'; END IF;
  IF v_actor.role='admin' AND v_target.role='admin' THEN RAISE EXCEPTION 'Only an owner can offboard an admin' USING errcode='42501'; END IF;
  IF v_actor.role='manager' AND v_target.role NOT IN ('staff','team_lead') THEN RAISE EXCEPTION 'Manager cannot offboard this staff member' USING errcode='42501'; END IF;
  IF p_successor_staff_id IS NOT NULL THEN
    SELECT * INTO v_successor FROM public.staff WHERE id=p_successor_staff_id AND business_id=v_actor.business_id AND COALESCE(is_active,active,true)=true FOR UPDATE;
    IF v_successor.id IS NULL THEN RAISE EXCEPTION 'Successor must be an active member of this organization' USING errcode='P0002'; END IF;
    IF v_successor.id=v_target.id THEN RAISE EXCEPTION 'Successor cannot be the departing staff member' USING errcode='P0001'; END IF;
  END IF;
  INSERT INTO public.staff_offboarding_cases(business_id,staff_id,successor_staff_id,initiated_by,reason,effective_at)
  VALUES(v_actor.business_id,v_target.id,v_successor.id,v_actor.id,nullif(trim(coalesce(p_reason,'')),''),coalesce(p_effective_at,now()))
  RETURNING id INTO v_case_id;

  IF v_successor.id IS NOT NULL THEN
    UPDATE public.deals SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items(case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action) VALUES(v_case_id,v_actor.business_id,v_target.id,v_successor.id,'deals','owner_id',v_count,'reassigned');
    UPDATE public.leads SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'leads','assigned_to',v_count,'reassigned',now());
    UPDATE public.lead_requests SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'lead_requests','assigned_to',v_count,'reassigned',now());
    UPDATE public.tasks SET assignee_id=v_successor.id WHERE assignee_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'tasks','assignee_id',v_count,'reassigned',now());
    UPDATE public.tickets SET assignee_id=v_successor.id WHERE assignee_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'tickets','assignee_id',v_count,'reassigned',now());
    UPDATE public.projects SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'projects','owner_id',v_count,'reassigned',now());
    UPDATE public.customer_success_accounts SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'customer_success_accounts','owner_id',v_count,'reassigned',now());
    UPDATE public.customer_success_actions SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'customer_success_actions','owner_id',v_count,'reassigned',now());
    UPDATE public.business_risks SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'business_risks','owner_id',v_count,'reassigned',now());
    UPDATE public.strategic_objectives SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'strategic_objectives','owner_id',v_count,'reassigned',now());
    UPDATE public.key_results SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'key_results','owner_id',v_count,'reassigned',now());
    UPDATE public.reality_gaps SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'reality_gaps','owner_id',v_count,'reassigned',now());
    UPDATE public.chat_conversations SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'chat_conversations','assigned_to',v_count,'reassigned',now());
    UPDATE public.portal_tickets SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'portal_tickets','assigned_to',v_count,'reassigned',now());
    UPDATE public.quality_checks SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'quality_checks','assigned_to',v_count,'reassigned',now());
    UPDATE public.field_visits SET assigned_staff_id=v_successor.id WHERE assigned_staff_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'field_visits','assigned_staff_id',v_count,'reassigned',now());
    UPDATE public.maintenance_records SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'maintenance_records','assigned_to',v_count,'reassigned',now());
    UPDATE public.quotes SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'quotes','assigned_to',v_count,'reassigned',now());
    UPDATE public.sales_orders SET assigned_to=v_successor.id WHERE assigned_to=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'sales_orders','assigned_to',v_count,'reassigned',now());
    UPDATE public.work_routes SET owner_id=v_successor.id WHERE owner_id=v_target.id AND business_id=v_actor.business_id;
    GET DIAGNOSTICS v_count=ROW_COUNT;
    INSERT INTO public.staff_offboarding_items VALUES(gen_random_uuid(),v_case_id,v_actor.business_id,v_target.id,v_successor.id,'work_routes','owner_id',v_count,'reassigned',now());
  END IF;

  UPDATE public.staff SET is_active=false,active=false,deactivated_at=coalesce(p_effective_at,now()),deactivated_by=v_actor.id,deactivation_reason=nullif(trim(coalesce(p_reason,'')),''),updated_at=now() WHERE id=v_target.id;
  INSERT INTO public.staff_offboarding_items(case_id,business_id,staff_id,successor_staff_id,table_name,column_name,records_count,action)
  VALUES(v_case_id,v_actor.business_id,v_target.id,v_successor.id,'staff','identity',1,'retained');
  v_summary=jsonb_build_object('case_id',v_case_id,'staff_id',v_target.id,'successor_staff_id',v_successor.id,'historical_records_preserved',true,'access_disabled',true,'effective_at',coalesce(p_effective_at,now()));
  UPDATE public.staff_offboarding_cases SET summary=v_summary WHERE id=v_case_id;
  RETURN v_summary;
END;
$function$;

REVOKE ALL ON FUNCTION public.offboard_staff(uuid,uuid,text,timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.offboard_staff(uuid,uuid,text,timestamptz) TO authenticated;
