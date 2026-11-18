-- Demand workflow RPCs must resolve the target entity's business first, then
-- require an explicitly active caller membership in that same business.
-- This closes inactive-membership access through get_current_staff(), which
-- returns all memberships and is not an authorization filter.

CREATE OR REPLACE FUNCTION public.create_lead_request(
  p_lead_id uuid,p_request_type text,p_title text,p_description text DEFAULT NULL,
  p_product_id uuid DEFAULT NULL,p_quantity numeric DEFAULT NULL,p_location text DEFAULT NULL,
  p_budget numeric DEFAULT NULL,p_urgency text DEFAULT 'normal',p_attachments jsonb DEFAULT '[]'::jsonb
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_business uuid; v_contact uuid; v_assignee uuid; v_id uuid; v_num integer;
  v_actor public.staff%ROWTYPE; v_lead public.leads%ROWTYPE;
BEGIN
  IF p_request_type IS NULL OR p_request_type !~ '^(product|service|inspection|consultation|callback|custom)$' THEN
    RAISE EXCEPTION 'invalid request type: %',p_request_type USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_lead FROM public.leads WHERE id=p_lead_id FOR UPDATE;
  IF v_lead.id IS NULL THEN RAISE EXCEPTION 'lead not found' USING ERRCODE='P0002'; END IF;
  v_business:=v_lead.business_id;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not a member' USING ERRCODE='42501'; END IF;

  IF p_product_id IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.products p WHERE p.id=p_product_id AND p.business_id=v_business
  ) THEN RAISE EXCEPTION 'invalid product' USING ERRCODE='42501'; END IF;

  v_assignee:=v_lead.assigned_to;
  IF v_assignee IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.staff s WHERE s.id=v_assignee AND s.business_id=v_business
      AND s.is_active IS TRUE AND s.active IS TRUE
  ) THEN v_assignee:=NULL; END IF;
  v_assignee:=COALESCE(v_assignee,v_actor.id);
  SELECT c.id INTO v_contact FROM public.contacts c
  WHERE c.lead_id=p_lead_id AND c.business_id=v_business LIMIT 1;

  INSERT INTO public.lead_requests(
    business_id,lead_id,contact_id,request_type,title,description,product_id,
    quantity,location,budget,urgency,assigned_to,attachments
  ) VALUES(
    v_business,p_lead_id,v_contact,p_request_type,p_title,p_description,p_product_id,
    p_quantity,p_location,p_budget,p_urgency,v_assignee,COALESCE(p_attachments,'[]'::jsonb)
  ) RETURNING id,request_number INTO v_id,v_num;

  UPDATE public.leads SET status='contacted',contacted_at=NOW()
  WHERE id=p_lead_id AND business_id=v_business AND status='new';

  INSERT INTO public.demand_activity(
    business_id,lead_id,actor_staff_id,action,entity_type,entity_id,details
  ) VALUES(
    v_business,p_lead_id,v_actor.id,'request.created','request',v_id,
    jsonb_build_object('request_type',p_request_type,'request_number',v_num,'title',p_title)
  );
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_quote(
  p_lead_id uuid,p_title text,p_items jsonb DEFAULT '[]'::jsonb,
  p_request_id uuid DEFAULT NULL,p_subtotal numeric DEFAULT NULL,p_vat numeric DEFAULT 0,
  p_valid_until timestamptz DEFAULT NULL,p_assigned_to uuid DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_business uuid; v_contact uuid; v_id uuid; v_total numeric; v_subtotal numeric;
  v_actor public.staff%ROWTYPE; v_assignee uuid; v_lead public.leads%ROWTYPE;
  v_request_business uuid;
BEGIN
  SELECT * INTO v_lead FROM public.leads WHERE id=p_lead_id FOR UPDATE;
  IF v_lead.id IS NULL THEN RAISE EXCEPTION 'lead not found' USING ERRCODE='P0002'; END IF;
  v_business:=v_lead.business_id;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not a member' USING ERRCODE='42501'; END IF;

  IF p_request_id IS NOT NULL THEN
    SELECT r.business_id INTO v_request_business FROM public.lead_requests r
    WHERE r.id=p_request_id AND r.lead_id=p_lead_id;
    IF v_request_business IS DISTINCT FROM v_business THEN RAISE EXCEPTION 'invalid request' USING ERRCODE='42501'; END IF;
  END IF;
  IF p_assigned_to IS NOT NULL THEN
    IF NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.id=p_assigned_to
      AND s.business_id=v_business AND s.is_active IS TRUE AND s.active IS TRUE) THEN
      RAISE EXCEPTION 'invalid assignee' USING ERRCODE='42501';
    END IF;
    v_assignee:=p_assigned_to;
  ELSE
    v_assignee:=v_actor.id;
  END IF;
  IF (p_subtotal IS NOT NULL AND p_subtotal<0) OR COALESCE(p_vat,0)<0 THEN
    RAISE EXCEPTION 'negative quote amount' USING ERRCODE='23514';
  END IF;
  IF p_valid_until IS NOT NULL AND p_valid_until<=NOW() THEN
    RAISE EXCEPTION 'quote expiry must be in the future' USING ERRCODE='22023';
  END IF;
  IF p_items IS NOT NULL AND jsonb_typeof(p_items)<>'array' THEN
    RAISE EXCEPTION 'quote items must be an array' USING ERRCODE='22023';
  END IF;
  SELECT c.id INTO v_contact FROM public.contacts c
  WHERE c.lead_id=p_lead_id AND c.business_id=v_business LIMIT 1;
  v_subtotal:=COALESCE(p_subtotal,(
    SELECT SUM((item->>'quantity')::numeric*(item->>'unit_price')::numeric)
    FROM jsonb_array_elements(COALESCE(p_items,'[]'::jsonb)) AS item
  ));
  IF COALESCE(v_subtotal,0)<0 THEN RAISE EXCEPTION 'negative quote subtotal' USING ERRCODE='23514'; END IF;
  v_total:=COALESCE(v_subtotal,0)+COALESCE(p_vat,0);

  INSERT INTO public.quotes(
    business_id,quote_number,lead_id,request_id,contact_id,client_name,client_email,
    title,items,subtotal,vat_amount,total,valid_until,assigned_to,access_token,status
  ) VALUES(
    v_business,'Q-'||upper(substring(encode(gen_random_bytes(6),'hex') from 1 for 10)),
    p_lead_id,p_request_id,v_contact,v_lead.full_name,v_lead.email,p_title,
    COALESCE(p_items,'[]'::jsonb),COALESCE(v_subtotal,0),COALESCE(p_vat,0),v_total,
    p_valid_until,v_assignee,encode(gen_random_bytes(24),'hex'),'draft'
  ) RETURNING id INTO v_id;

  IF p_request_id IS NOT NULL THEN
    UPDATE public.lead_requests SET status='quoted',updated_at=NOW()
    WHERE id=p_request_id AND business_id=v_business AND lead_id=p_lead_id
      AND status IN ('new','reviewing','qualified');
  END IF;
  INSERT INTO public.demand_activity(
    business_id,lead_id,actor_staff_id,action,entity_type,entity_id,details
  ) VALUES(v_business,p_lead_id,v_actor.id,'quote.created','quote',v_id,jsonb_build_object('total',v_total));
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_sales_order(
  p_lead_id uuid DEFAULT NULL,p_request_id uuid DEFAULT NULL,p_quote_id uuid DEFAULT NULL,
  p_contact_id uuid DEFAULT NULL,p_items jsonb DEFAULT '[]'::jsonb,p_total numeric DEFAULT 0,
  p_title text DEFAULT NULL,p_assigned_to uuid DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_business uuid; v_assignee uuid; v_id uuid; v_num integer;
  v_lead uuid:=p_lead_id; v_contact uuid:=p_contact_id;
  v_actor public.staff%ROWTYPE; v_quote public.quotes%ROWTYPE;
  v_request public.lead_requests%ROWTYPE; v_lead_row public.leads%ROWTYPE;
BEGIN
  IF p_total IS NULL OR p_total<0 THEN RAISE EXCEPTION 'invalid order total' USING ERRCODE='22023'; END IF;
  IF p_quote_id IS NOT NULL THEN
    SELECT * INTO v_quote FROM public.quotes q WHERE q.id=p_quote_id FOR UPDATE;
    IF v_quote.id IS NULL OR v_quote.status<>'accepted' THEN RAISE EXCEPTION 'accepted quote not found' USING ERRCODE='P0002'; END IF;
    v_business:=v_quote.business_id; v_assignee:=v_quote.assigned_to;
    v_lead:=v_quote.lead_id; p_request_id:=v_quote.request_id; v_contact:=v_quote.contact_id;
    IF p_total IS DISTINCT FROM v_quote.total THEN RAISE EXCEPTION 'order total must match accepted quote' USING ERRCODE='23514'; END IF;
  ELSIF p_request_id IS NOT NULL THEN
    SELECT * INTO v_request FROM public.lead_requests r WHERE r.id=p_request_id FOR UPDATE;
    IF v_request.id IS NULL THEN RAISE EXCEPTION 'request not found' USING ERRCODE='P0002'; END IF;
    v_business:=v_request.business_id; v_assignee:=v_request.assigned_to;
    v_lead:=v_request.lead_id; v_contact:=COALESCE(v_contact,v_request.contact_id);
  ELSIF p_lead_id IS NOT NULL THEN
    SELECT * INTO v_lead_row FROM public.leads l WHERE l.id=p_lead_id FOR UPDATE;
    IF v_lead_row.id IS NULL THEN RAISE EXCEPTION 'lead not found' USING ERRCODE='P0002'; END IF;
    v_business:=v_lead_row.business_id; v_assignee:=v_lead_row.assigned_to; v_lead:=v_lead_row.id;
  ELSE
    RAISE EXCEPTION 'order must reference a lead, request or quote' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not a member' USING ERRCODE='42501'; END IF;

  IF v_assignee IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.staff s WHERE s.id=v_assignee AND s.business_id=v_business
      AND s.is_active IS TRUE AND s.active IS TRUE
  ) THEN v_assignee:=NULL; END IF;
  IF p_assigned_to IS NOT NULL THEN
    IF NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.id=p_assigned_to
      AND s.business_id=v_business AND s.is_active IS TRUE AND s.active IS TRUE) THEN
      RAISE EXCEPTION 'invalid assignee' USING ERRCODE='42501';
    END IF;
    v_assignee:=p_assigned_to;
  END IF;
  v_assignee:=COALESCE(v_assignee,v_actor.id);

  IF v_lead IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.leads l WHERE l.id=v_lead AND l.business_id=v_business
  ) THEN RAISE EXCEPTION 'invalid lead' USING ERRCODE='42501'; END IF;
  IF v_contact IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.contacts c WHERE c.id=v_contact AND c.business_id=v_business
  ) THEN RAISE EXCEPTION 'invalid contact' USING ERRCODE='42501'; END IF;
  IF p_request_id IS NOT NULL AND NOT EXISTS(
    SELECT 1 FROM public.lead_requests r WHERE r.id=p_request_id AND r.business_id=v_business
  ) THEN RAISE EXCEPTION 'invalid request' USING ERRCODE='42501'; END IF;
  IF p_items IS NOT NULL AND jsonb_typeof(p_items)<>'array' THEN
    RAISE EXCEPTION 'order items must be an array' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.sales_orders(
    business_id,contact_id,lead_id,request_id,quote_id,items,total,status,assigned_to
  ) VALUES(
    v_business,v_contact,v_lead,p_request_id,p_quote_id,COALESCE(p_items,'[]'::jsonb),
    p_total,'confirmed',v_assignee
  ) RETURNING id,order_number INTO v_id,v_num;

  IF p_quote_id IS NOT NULL THEN
    UPDATE public.quotes SET status='converted',updated_at=NOW()
    WHERE id=p_quote_id AND business_id=v_business AND status='accepted';
  END IF;
  IF p_request_id IS NOT NULL THEN
    UPDATE public.lead_requests SET status='accepted',updated_at=NOW()
    WHERE id=p_request_id AND business_id=v_business
      AND status IN ('new','reviewing','qualified','quoted');
  END IF;
  INSERT INTO public.demand_activity(
    business_id,lead_id,actor_staff_id,action,entity_type,entity_id,details
  ) VALUES(
    v_business,v_lead,v_actor.id,'order.created','order',v_id,
    jsonb_build_object('order_number',v_num,'total',p_total,'title',p_title)
  );
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_demand(
  p_entity text,p_entity_id uuid,p_to_status text,p_lost_reason text DEFAULT NULL
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business uuid; v_lead uuid; v_actor public.staff%ROWTYPE;
BEGIN
  IF p_entity='request' THEN
    SELECT r.business_id,r.lead_id INTO v_business,v_lead
    FROM public.lead_requests r WHERE r.id=p_entity_id FOR UPDATE;
  ELSIF p_entity='quote' THEN
    SELECT q.business_id,q.lead_id INTO v_business,v_lead
    FROM public.quotes q WHERE q.id=p_entity_id FOR UPDATE;
  ELSIF p_entity='order' THEN
    SELECT o.business_id,o.lead_id INTO v_business,v_lead
    FROM public.sales_orders o WHERE o.id=p_entity_id FOR UPDATE;
  ELSE
    RAISE EXCEPTION 'invalid entity' USING ERRCODE='22023';
  END IF;
  IF v_business IS NULL THEN RAISE EXCEPTION 'entity not found' USING ERRCODE='P0002'; END IF;

  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not a member' USING ERRCODE='42501'; END IF;

  IF p_entity='request' THEN
    IF p_to_status IS NULL OR p_to_status !~ '^(new|reviewing|qualified|quoted|accepted|fulfilled|rejected|abandoned)$' THEN RAISE EXCEPTION 'invalid status' USING ERRCODE='22023'; END IF;
    UPDATE public.lead_requests SET status=p_to_status,lost_reason=COALESCE(p_lost_reason,lost_reason),updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  ELSIF p_entity='quote' THEN
    IF p_to_status IS NULL OR p_to_status !~ '^(draft|sent|viewed|accepted|rejected|expired|converted)$' THEN RAISE EXCEPTION 'invalid status' USING ERRCODE='22023'; END IF;
    UPDATE public.quotes SET status=p_to_status,updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  ELSE
    IF p_to_status IS NULL OR p_to_status !~ '^(confirmed|in_fulfilment|fulfilled|completed|cancelled)$' THEN RAISE EXCEPTION 'invalid status' USING ERRCODE='22023'; END IF;
    UPDATE public.sales_orders SET status=p_to_status,
      fulfilled_at=CASE WHEN p_to_status='fulfilled' THEN NOW() ELSE fulfilled_at END,
      completed_at=CASE WHEN p_to_status='completed' THEN NOW() ELSE completed_at END,
      cancelled_at=CASE WHEN p_to_status='cancelled' THEN NOW() ELSE cancelled_at END,
      cancel_reason=COALESCE(p_lost_reason,cancel_reason),updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  END IF;
  INSERT INTO public.demand_activity(business_id,lead_id,actor_staff_id,action,entity_type,entity_id,details)
  VALUES(v_business,v_lead,v_actor.id,p_entity||'.status_change',p_entity,p_entity_id,
    jsonb_build_object('to_status',p_to_status,'lost_reason',p_lost_reason));
  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_demand(
  p_entity_id uuid,p_entity_type text,p_new_status text
) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business uuid; v_actor public.staff%ROWTYPE;
BEGIN
  IF p_entity_type='request' THEN
    SELECT business_id INTO v_business FROM public.lead_requests WHERE id=p_entity_id FOR UPDATE;
  ELSIF p_entity_type='quote' THEN
    SELECT business_id INTO v_business FROM public.quotes WHERE id=p_entity_id FOR UPDATE;
  ELSIF p_entity_type='order' THEN
    SELECT business_id INTO v_business FROM public.sales_orders WHERE id=p_entity_id FOR UPDATE;
  ELSE
    RAISE EXCEPTION 'unsupported entity type' USING ERRCODE='22023';
  END IF;
  IF v_business IS NULL THEN RAISE EXCEPTION 'entity not found' USING ERRCODE='P0002'; END IF;
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'not authorized' USING ERRCODE='42501'; END IF;
  IF p_entity_type='request' THEN
    UPDATE public.lead_requests SET status=p_new_status,updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  ELSIF p_entity_type='quote' THEN
    UPDATE public.quotes SET status=p_new_status,updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  ELSE
    UPDATE public.sales_orders SET status=p_new_status,updated_at=NOW()
    WHERE id=p_entity_id AND business_id=v_business;
  END IF;
  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.demand_pipeline(p_business uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
    AND s.business_id=p_business AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN '{"authorized":false}'::jsonb;
  END IF;
  RETURN jsonb_build_object(
    'requests',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM(
      SELECT status,count(*)::int AS count FROM public.lead_requests
      WHERE business_id=p_business GROUP BY status ORDER BY status
    ) x),'[]'::jsonb),
    'quotes',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM(
      SELECT status,count(*)::int AS count FROM public.quotes
      WHERE business_id=p_business GROUP BY status ORDER BY status
    ) x),'[]'::jsonb),
    'orders',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM(
      SELECT status,count(*)::int AS count FROM public.sales_orders
      WHERE business_id=p_business GROUP BY status ORDER BY status
    ) x),'[]'::jsonb)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.demand_revenue(
  p_business uuid,p_from timestamptz DEFAULT NOW()-INTERVAL '90 days',p_to timestamptz DEFAULT NOW()
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v jsonb;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.user_id=auth.uid()
    AND s.business_id=p_business AND s.is_active IS TRUE AND s.active IS TRUE) THEN
    RETURN '{"authorized":false}'::jsonb;
  END IF;
  SELECT jsonb_build_object('orders',count(*)::int,'revenue',COALESCE(sum(total),0),'from',p_from,'to',p_to)
  INTO v FROM public.sales_orders
  WHERE business_id=p_business AND created_at BETWEEN p_from AND p_to AND status NOT IN('cancelled');
  RETURN v;
END;
$$;

REVOKE ALL ON FUNCTION public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.create_quote(uuid,text,jsonb,uuid,numeric,numeric,timestamptz,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.create_sales_order(uuid,uuid,uuid,uuid,jsonb,numeric,text,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.transition_demand(text,uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.transition_demand(uuid,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.demand_pipeline(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.demand_revenue(uuid,timestamptz,timestamptz) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_quote(uuid,text,jsonb,uuid,numeric,numeric,timestamptz,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_sales_order(uuid,uuid,uuid,uuid,jsonb,numeric,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_demand(text,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_demand(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.demand_pipeline(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.demand_revenue(uuid,timestamptz,timestamptz) TO authenticated;
