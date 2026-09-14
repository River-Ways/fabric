-- Security hardening applied to production via Supabase migration.
-- Prevents manager role escalation through invites and prevents subsidiary
-- creation from upgrading an existing organization membership.

CREATE OR REPLACE FUNCTION public.create_invite(p_email text, p_role text DEFAULT 'staff'::text, p_member_kind text DEFAULT 'staff'::text, p_business_id uuid DEFAULT NULL::uuid, p_expires_days integer DEFAULT 7)
RETURNS TABLE(p_token text, p_join_url text, p_business_name text, p_seat_available boolean)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business_id uuid; v_inviter staff%ROWTYPE; v_seat_ok boolean; v_token text; v_role text := lower(btrim(p_role)); v_kind text := lower(btrim(p_member_kind)); v_days integer;
BEGIN
 SELECT * INTO v_inviter FROM public.staff s WHERE s.user_id=auth.uid() AND COALESCE(s.is_active,s.active,true) LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only active business members can send invites.' USING ERRCODE='42501'; END IF;
 v_business_id:=COALESCE(p_business_id,v_inviter.business_id);
 IF v_inviter.business_id IS DISTINCT FROM v_business_id OR v_inviter.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized to invite to this business.' USING ERRCODE='42501'; END IF;
 IF p_email IS NULL OR btrim(p_email)='' THEN RAISE EXCEPTION 'Invitee email is required' USING ERRCODE='23502'; END IF;
 IF v_role NOT IN ('admin','manager','team_lead','staff') THEN RAISE EXCEPTION 'Invalid role. Allowed: admin, manager, team_lead, staff.' USING ERRCODE='23514'; END IF;
 IF v_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN RAISE EXCEPTION 'Invalid member kind. Allowed: staff, consultant, vendor, expert, partner.' USING ERRCODE='23514'; END IF;
 IF v_inviter.role='manager' AND v_role IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Managers cannot grant elevated administrative roles.' USING ERRCODE='42501'; END IF;
 IF v_inviter.role='admin' AND v_role='owner' THEN RAISE EXCEPTION 'Owner role cannot be granted by invite.' USING ERRCODE='42501'; END IF;
 v_days:=LEAST(GREATEST(COALESCE(p_expires_days,7),1),30);
 SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
 IF v_seat_ok IS NOT TRUE THEN RETURN QUERY SELECT NULL::text,NULL::text,NULL::text,false; RETURN; END IF;
 IF EXISTS(SELECT 1 FROM public.invites WHERE business_id=v_business_id AND email=lower(btrim(p_email)) AND used=false AND (expires_at IS NULL OR expires_at>now())) THEN RAISE EXCEPTION 'A pending invite already exists for this email.' USING ERRCODE='23505'; END IF;
 v_token:=encode(gen_random_bytes(32),'hex');
 INSERT INTO public.invites(business_id,email,role,member_kind,token,created_by,expires_at) VALUES(v_business_id,lower(btrim(p_email)),v_role,v_kind,v_token,v_inviter.id,now()+(v_days||' days')::interval);
 RETURN QUERY SELECT v_token,'/join/'||v_token,(SELECT name FROM public.businesses WHERE id=v_business_id),true;
END $$;
REVOKE ALL ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_subsidiary(p_name text, p_entity_type text DEFAULT 'subsidiary'::text, p_parent_business_id uuid DEFAULT NULL::uuid, p_industry text DEFAULT NULL::text, p_business_model text DEFAULT NULL::text, p_description text DEFAULT NULL::text)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_parent businesses%ROWTYPE; v_org_id uuid; v_new_biz_id uuid; v_creator_staff staff%ROWTYPE; v_is_authorized boolean:=false;
BEGIN
 IF p_name IS NULL OR btrim(p_name)='' THEN RAISE EXCEPTION 'Subsidiary name is required' USING ERRCODE='23502'; END IF;
 IF p_entity_type NOT IN ('subsidiary','branch','business_unit') THEN RAISE EXCEPTION 'Invalid entity_type. Must be subsidiary, branch, or business_unit.' USING ERRCODE='23514'; END IF;
 SELECT * INTO v_creator_staff FROM public.staff s WHERE s.user_id=auth.uid() AND COALESCE(s.is_active,s.active,true) LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only active business members can create subsidiaries.' USING ERRCODE='42501'; END IF;
 IF p_parent_business_id IS NOT NULL THEN SELECT * INTO v_parent FROM public.businesses WHERE id=p_parent_business_id; ELSE SELECT * INTO v_parent FROM public.businesses WHERE id=v_creator_staff.business_id; END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'Parent business not found' USING ERRCODE='23503'; END IF;
 v_org_id:=v_parent.organization_id;
 IF v_org_id IS NULL THEN RAISE EXCEPTION 'Parent business has no organization. Cannot create subsidiary.' USING ERRCODE='55000'; END IF;
 SELECT EXISTS(SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=v_org_id AND om.user_id=auth.uid() AND om.is_active=true AND om.role IN ('group_owner','group_admin')) OR EXISTS(SELECT 1 FROM public.staff s WHERE s.business_id=v_parent.id AND s.user_id=auth.uid() AND COALESCE(s.is_active,s.active,true) AND s.role='owner') INTO v_is_authorized;
 IF NOT v_is_authorized THEN RAISE EXCEPTION 'Not authorized to create subsidiaries in this organization.' USING ERRCODE='42501'; END IF;
 INSERT INTO public.businesses(name,industry,organization_id,parent_business_id,entity_type) VALUES(p_name,p_industry,v_org_id,v_parent.id,p_entity_type) RETURNING id INTO v_new_biz_id;
 INSERT INTO public.organization_memberships(organization_id,user_id,role,is_active) VALUES(v_org_id,auth.uid(),'group_admin',true) ON CONFLICT (organization_id,user_id) DO NOTHING;
 INSERT INTO public.staff(business_id,user_id,name,email,role) VALUES(v_new_biz_id,v_creator_staff.user_id,v_creator_staff.name,v_creator_staff.email,'owner') ON CONFLICT (business_id,user_id) DO NOTHING;
 BEGIN INSERT INTO public.subsidiary_profiles(business_id,display_name,description,industry,business_model) VALUES(v_new_biz_id,p_name,p_description,p_industry,p_business_model) ON CONFLICT(business_id) DO NOTHING; EXCEPTION WHEN undefined_table THEN NULL; END;
 BEGIN INSERT INTO public.crm_configurations(business_id) VALUES(v_new_biz_id) ON CONFLICT(business_id) DO NOTHING; EXCEPTION WHEN undefined_table THEN NULL; END;
 BEGIN INSERT INTO public.crm_pipeline_stages(business_id,name,key,position,probability,stage_type) VALUES(v_new_biz_id,'Prospect','prospect',0,10,'open'),(v_new_biz_id,'Qualified','qualified',1,30,'open'),(v_new_biz_id,'Proposal','proposal',2,55,'open'),(v_new_biz_id,'Negotiation','negotiation',3,75,'open'),(v_new_biz_id,'Won','won',4,100,'won'),(v_new_biz_id,'Lost','lost',5,0,'lost') ON CONFLICT(business_id,key) DO NOTHING; EXCEPTION WHEN undefined_table THEN NULL; END;
 RETURN v_new_biz_id;
END $$;
REVOKE ALL ON FUNCTION public.create_subsidiary(text,text,uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_subsidiary(text,text,uuid,text,text,text) TO authenticated;
