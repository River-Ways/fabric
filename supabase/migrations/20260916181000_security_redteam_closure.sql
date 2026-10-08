-- Red-team closure: explicit caller authorization for SECURITY DEFINER paths.
DO $$ DECLARE r record; d text; BEGIN
  FOR r IN SELECT oid FROM pg_proc WHERE oid IN (
    'public.compute_business_health(uuid)'::regprocedure,'public.current_business_health(uuid)'::regprocedure,
    'public.monthly_review(uuid,date,date)'::regprocedure,'public.refresh_business_metrics(uuid)'::regprocedure,
    'public.run_system_health_audit(uuid)'::regprocedure,'public.trust_health(uuid)'::regprocedure
  ) LOOP SELECT pg_get_functiondef(r.oid) INTO d;
    d := replace(d,'IF current_user <> ''postgres'' THEN PERFORM public.assert_business_access(p_business_id); END IF;','PERFORM public.assert_business_access(p_business_id);');
    EXECUTE d; END LOOP; END $$;

CREATE OR REPLACE FUNCTION public.ensure_business_default_accounts(p_business_id uuid,p_currency text DEFAULT 'NGN')
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','pg_temp' AS $function$
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  INSERT INTO public.accounts(business_id,code,name,type,is_active,is_cash,currency,description)
  VALUES (p_business_id,'1000','Cash','asset',true,true,COALESCE(p_currency,'NGN'),'System default cash account'),
         (p_business_id,'1100','Accounts Receivable','asset',true,false,COALESCE(p_currency,'NGN'),'System default receivables account'),
         (p_business_id,'4000','Sales Revenue','revenue',true,false,COALESCE(p_currency,'NGN'),'System default sales revenue account')
  ON CONFLICT DO NOTHING;
END; $function$;

CREATE OR REPLACE FUNCTION public.get_effective_business_entitlement(p_business_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $function$
DECLARE v_ent public.business_entitlements%rowtype; v_in_trial boolean; v_features jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.business_id=p_business_id AND s.user_id=auth.uid() AND COALESCE(s.is_active,s.active,true)) THEN RETURN jsonb_build_object('authorized',false); END IF;
  SELECT * INTO v_ent FROM public.business_entitlements WHERE business_id=p_business_id LIMIT 1;
  IF NOT FOUND THEN RETURN jsonb_build_object('authorized',false); END IF;
  v_in_trial := v_ent.plan='free' AND v_ent.trial_ends_at IS NOT NULL AND v_ent.trial_ends_at > now();
  v_features := CASE WHEN v_in_trial THEN jsonb_build_object('time_tracking',true,'invoicing',true,'api_access',true,'custom_branding',true,'advanced_analytics',true,'unlimited_team',true,'multi_currency',true,'automations',true,'campaigns',true,'social_media',true,'whatsapp',true,'sms',true,'payments',true,'multi_bank',true,'inventory',true,'projects',true,'crm',true,'support_tickets',true,'live_chat',true,'knowledge_base',true,'recognition',true) ELSE coalesce(v_ent.features,'{}'::jsonb) END;
  RETURN jsonb_build_object('authorized',true,'business_id',p_business_id,'plan',v_ent.plan,'in_trial',v_in_trial,'trial_started_at',v_ent.trial_started_at,'trial_ends_at',v_ent.trial_ends_at,'features',v_features,'team_limit',v_ent.team_limit,'storage_limit_mb',v_ent.storage_limit_mb);
END; $function$;

CREATE OR REPLACE FUNCTION public.log_security_event(p_event_type text,p_user_id uuid DEFAULT NULL,p_email text DEFAULT NULL,p_ip_address text DEFAULT NULL,p_user_agent text DEFAULT NULL,p_business_id uuid DEFAULT NULL,p_metadata jsonb DEFAULT '{}'::jsonb,p_success boolean DEFAULT true)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $function$
DECLARE v_user_id uuid := auth.uid(); v_email text; v_caller_role text := current_setting('request.jwt.claim.role',true);
BEGIN
  IF v_caller_role = 'service_role' THEN v_user_id := COALESCE(p_user_id,v_user_id);
  ELSE
    IF v_user_id IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
    IF p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM v_user_id THEN RAISE EXCEPTION 'Cannot log an event for another user' USING ERRCODE='42501'; END IF;
    IF p_business_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.staff cs WHERE cs.user_id=v_user_id AND cs.business_id=p_business_id AND COALESCE(cs.is_active,cs.active,true)) THEN RAISE EXCEPTION 'Business access denied' USING ERRCODE='42501'; END IF;
  END IF;
  SELECT u.email INTO v_email FROM auth.users u WHERE u.id=v_user_id;
  INSERT INTO public.security_audit_log(event_type,user_id,email,ip_address,user_agent,business_id,metadata,success) VALUES(p_event_type,v_user_id,COALESCE(v_email,p_email),p_ip_address,p_user_agent,p_business_id,COALESCE(p_metadata,'{}'::jsonb),p_success);
END; $function$;

-- Same defensive resolution as 20260916192000: these three functions are not
-- defined by any migration, so ::regprocedure aborted the file even though the
-- loop had nothing to iterate over.
DO $$ DECLARE r record; d text; BEGIN
  FOR r IN SELECT oid FROM pg_proc WHERE oid IN (
    SELECT to_regprocedure(n) FROM unnest(ARRAY[
      'public.verify_business_os_journeys(uuid)',
      'public.verify_business_os_downstream_effects(uuid)',
      'public.verify_business_os_transaction_chains(uuid)'
    ]) AS n WHERE to_regprocedure(n) IS NOT NULL
  ) LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;
    IF position('platform admin required' in d)=0 THEN
      d := regexp_replace(d,'BEGIN[[:space:]]*',E'BEGIN\n  IF current_setting(''request.jwt.claim.role'',true) <> ''service_role'' AND NOT public.is_platform_admin() THEN RAISE EXCEPTION ''platform admin required'' USING ERRCODE=''42501''; END IF;\n',1);
      EXECUTE d;
    END IF;
  END LOOP;
END $$;

-- Each target is guarded: the verify_business_os_* family is not defined anywhere
-- in the migration chain, so an unguarded REVOKE aborted the whole file and the
-- policy hardening below it never applied on a fresh replay. Where a function is
-- genuinely absent the revoke is a no-op, which is the intended fail-closed state.
DO $$
DECLARE fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.derive_canonical_graph_links()',
    'public.emit_canonical_transaction_event()',
    'public.enforce_demand_state_transition()',
    'public.post_invoice_to_ledger()',
    'public.ensure_business_default_accounts(uuid,text)',
    'public.verify_business_os_transaction_chains(uuid)',
    'public.verify_business_os_journeys(uuid)',
    'public.verify_business_os_downstream_effects(uuid)'
  ] LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', fn);
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
  END LOOP;

  FOREACH fn IN ARRAY ARRAY[
    'public.verify_business_os_transaction_chains(uuid)',
    'public.verify_business_os_journeys(uuid)',
    'public.verify_business_os_downstream_effects(uuid)'
  ] LOOP
    BEGIN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn);
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
  END LOOP;
END $$;

DROP POLICY IF EXISTS "clients_business_modify" ON public.clients;
CREATE POLICY "clients_business_modify" ON public.clients FOR ALL TO authenticated USING (business_id=(SELECT business_id FROM public.get_current_staff())) WITH CHECK (business_id=(SELECT business_id FROM public.get_current_staff()));
DROP POLICY IF EXISTS "clients_business_select" ON public.clients;
CREATE POLICY "clients_business_select" ON public.clients FOR SELECT TO authenticated USING (business_id=(SELECT business_id FROM public.get_current_staff()));