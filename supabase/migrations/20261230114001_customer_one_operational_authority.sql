-- Customer One operational authority:
-- - only an existing business owner may grant the owner role
-- - active_role changes must pass through the held-role validation RPC
-- - staff cannot reactivate themselves or self-assign platform beta access
-- - CRM/invoice writes follow the canonical core-role matrix
-- - contact/deal/invoice relationships cannot cross business boundaries

CREATE OR REPLACE FUNCTION public.current_business_role(p_business_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_role text;
BEGIN
  SELECT COALESCE(public.get_staff_roles(gcs.id)->>'effective', gcs.role)
    INTO v_role
  FROM public.get_current_staff() gcs
  WHERE gcs.business_id = p_business_id
  LIMIT 1;

  RETURN v_role;
END;
$function$;

REVOKE ALL ON FUNCTION public.current_business_role(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_business_role(uuid) TO authenticated;

-- Keep the existing owner/admin management contract, but do not let an admin
-- grant the owner role to themselves or another member.
CREATE OR REPLACE FUNCTION public.enforce_staff_role_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_caller_role text;
BEGIN
  IF NEW.role IS DISTINCT FROM OLD.role
     OR NEW.member_kind IS DISTINCT FROM OLD.member_kind THEN
    v_caller_role := public.current_business_role(OLD.business_id);

    IF v_caller_role IS NULL OR v_caller_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Only owners/admins may change staff role or member kind.'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.role = 'owner'
       AND OLD.role IS DISTINCT FROM 'owner'
       AND v_caller_role <> 'owner' THEN
      RAISE EXCEPTION 'Only the current business owner may grant the owner role.'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.member_kind = 'owner'
       AND OLD.member_kind IS DISTINCT FROM 'owner'
       AND v_caller_role <> 'owner' THEN
      RAISE EXCEPTION 'Only the current business owner may grant owner membership.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

-- The broad self-update policy is retained for ordinary profile fields, but
-- sensitive authority/lifecycle columns are guarded independently. The
-- SECURITY INVOKER context is deliberate: set_active_role/clear_active_role
-- run as their postgres-owned SECURITY DEFINER function owner; direct browser
-- UPDATE runs as authenticated and is rejected.
CREATE OR REPLACE FUNCTION public.enforce_staff_sensitive_field_updates()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'pg_catalog', 'public', 'auth'
AS $function$
DECLARE
  v_caller_role text;
BEGIN
  IF NEW.active_role IS DISTINCT FROM OLD.active_role
     AND current_user NOT IN ('postgres', 'service_role') THEN
    RAISE EXCEPTION 'Use set_active_role() or clear_active_role() to change the active role.'
      USING ERRCODE = '42501';
  END IF;

  IF (
       NEW.is_active IS DISTINCT FROM OLD.is_active
       OR NEW.active IS DISTINCT FROM OLD.active
       OR NEW.deactivated_at IS DISTINCT FROM OLD.deactivated_at
       OR NEW.deactivated_by IS DISTINCT FROM OLD.deactivated_by
       OR NEW.deactivation_reason IS DISTINCT FROM OLD.deactivation_reason
     )
     AND current_user NOT IN ('postgres', 'service_role') THEN
    v_caller_role := public.current_business_role(OLD.business_id);
    IF v_caller_role NOT IN ('owner', 'admin')
       AND NOT public.is_platform_admin() THEN
      RAISE EXCEPTION 'Only a business owner/admin or authorized River Ways platform operator may change staff activation state.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NEW.is_beta_tester IS DISTINCT FROM OLD.is_beta_tester
     AND current_user NOT IN ('postgres', 'service_role')
     AND NOT public.is_platform_admin() THEN
    RAISE EXCEPTION 'Only an authorized River Ways platform operator may change beta access.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS staff_sensitive_field_guard ON public.staff;
CREATE TRIGGER staff_sensitive_field_guard
BEFORE UPDATE OF active_role, is_active, active, deactivated_at, deactivated_by,
                 deactivation_reason, is_beta_tester
ON public.staff
FOR EACH ROW
EXECUTE FUNCTION public.enforce_staff_sensitive_field_updates();

REVOKE ALL ON FUNCTION public.enforce_staff_sensitive_field_updates() FROM PUBLIC, anon, authenticated;

-- Enforce same-business relationship integrity even for SECURITY DEFINER and
-- service-role writers that bypass RLS.
CREATE OR REPLACE FUNCTION public.enforce_deal_contact_business()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NEW.contact_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.contacts c
       WHERE c.id = NEW.contact_id
         AND c.business_id = NEW.business_id
     ) THEN
    RAISE EXCEPTION 'Deal contact must belong to the same business.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS deals_contact_same_business_guard ON public.deals;
CREATE TRIGGER deals_contact_same_business_guard
BEFORE INSERT OR UPDATE OF contact_id, business_id
ON public.deals
FOR EACH ROW
EXECUTE FUNCTION public.enforce_deal_contact_business();

CREATE OR REPLACE FUNCTION public.enforce_contact_deal_business()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NEW.deal_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.deals d
       WHERE d.id = NEW.deal_id
         AND d.business_id = NEW.business_id
     ) THEN
    RAISE EXCEPTION 'Contact deal must belong to the same business.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS contacts_deal_same_business_guard ON public.contacts;
CREATE TRIGGER contacts_deal_same_business_guard
BEFORE INSERT OR UPDATE OF deal_id, business_id
ON public.contacts
FOR EACH ROW
EXECUTE FUNCTION public.enforce_contact_deal_business();

CREATE OR REPLACE FUNCTION public.enforce_invoice_deal_business()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  IF NEW.deal_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.deals d
       WHERE d.id = NEW.deal_id
         AND d.business_id = NEW.business_id
     ) THEN
    RAISE EXCEPTION 'Invoice deal must belong to the same business.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS invoices_deal_same_business_guard ON public.invoices;
CREATE TRIGGER invoices_deal_same_business_guard
BEFORE INSERT OR UPDATE OF deal_id, business_id
ON public.invoices
FOR EACH ROW
EXECUTE FUNCTION public.enforce_invoice_deal_business();

REVOKE ALL ON FUNCTION public.enforce_deal_contact_business() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.enforce_contact_deal_business() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.enforce_invoice_deal_business() FROM PUBLIC, anon, authenticated;

-- Contacts: manager+ may create/edit; owner/admin may delete.
DROP POLICY IF EXISTS contacts_insert_same_business ON public.contacts;
CREATE POLICY contacts_insert_same_business
ON public.contacts FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = contacts.business_id)
  AND public.current_business_role(contacts.business_id) = ANY (ARRAY['owner','admin','manager']::text[])
  AND (contacts.deal_id IS NULL OR EXISTS (
    SELECT 1 FROM public.deals d
    WHERE d.id = contacts.deal_id AND d.business_id = contacts.business_id
  ))
);

DROP POLICY IF EXISTS contacts_update_same_business ON public.contacts;
CREATE POLICY contacts_update_same_business
ON public.contacts FOR UPDATE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = contacts.business_id)
  AND public.current_business_role(contacts.business_id) = ANY (ARRAY['owner','admin','manager']::text[])
)
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = contacts.business_id)
  AND public.current_business_role(contacts.business_id) = ANY (ARRAY['owner','admin','manager']::text[])
  AND (contacts.deal_id IS NULL OR EXISTS (
    SELECT 1 FROM public.deals d
    WHERE d.id = contacts.deal_id AND d.business_id = contacts.business_id
  ))
);

DROP POLICY IF EXISTS contacts_delete_same_business ON public.contacts;
CREATE POLICY contacts_delete_same_business
ON public.contacts FOR DELETE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = contacts.business_id)
  AND public.current_business_role(contacts.business_id) = ANY (ARRAY['owner','admin']::text[])
);

-- Deals: manager/team_lead+ may create/edit; owner/admin may delete.
DROP POLICY IF EXISTS deals_insert_same_business ON public.deals;
CREATE POLICY deals_insert_same_business
ON public.deals FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = deals.business_id)
  AND public.current_business_role(deals.business_id) = ANY (ARRAY['owner','admin','manager','team_lead']::text[])
  AND (deals.contact_id IS NULL OR EXISTS (
    SELECT 1 FROM public.contacts c
    WHERE c.id = deals.contact_id AND c.business_id = deals.business_id
  ))
);

DROP POLICY IF EXISTS deals_update_same_business ON public.deals;
CREATE POLICY deals_update_same_business
ON public.deals FOR UPDATE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = deals.business_id)
  AND public.current_business_role(deals.business_id) = ANY (ARRAY['owner','admin','manager','team_lead']::text[])
)
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = deals.business_id)
  AND public.current_business_role(deals.business_id) = ANY (ARRAY['owner','admin','manager','team_lead']::text[])
  AND (deals.contact_id IS NULL OR EXISTS (
    SELECT 1 FROM public.contacts c
    WHERE c.id = deals.contact_id AND c.business_id = deals.business_id
  ))
);

DROP POLICY IF EXISTS deals_delete_same_business ON public.deals;
CREATE POLICY deals_delete_same_business
ON public.deals FOR DELETE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = deals.business_id)
  AND public.current_business_role(deals.business_id) = ANY (ARRAY['owner','admin']::text[])
);

-- Invoices: manager+ may create; owner/admin may edit or delete.
DROP POLICY IF EXISTS invoices_insert_same_business ON public.invoices;
CREATE POLICY invoices_insert_same_business
ON public.invoices FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = invoices.business_id)
  AND public.current_business_role(invoices.business_id) = ANY (ARRAY['owner','admin','manager']::text[])
  AND (invoices.deal_id IS NULL OR EXISTS (
    SELECT 1 FROM public.deals d
    WHERE d.id = invoices.deal_id AND d.business_id = invoices.business_id
  ))
);

DROP POLICY IF EXISTS invoices_update_same_business ON public.invoices;
CREATE POLICY invoices_update_same_business
ON public.invoices FOR UPDATE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = invoices.business_id)
  AND public.current_business_role(invoices.business_id) = ANY (ARRAY['owner','admin']::text[])
)
WITH CHECK (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = invoices.business_id)
  AND public.current_business_role(invoices.business_id) = ANY (ARRAY['owner','admin']::text[])
  AND (invoices.deal_id IS NULL OR EXISTS (
    SELECT 1 FROM public.deals d
    WHERE d.id = invoices.deal_id AND d.business_id = invoices.business_id
  ))
);

DROP POLICY IF EXISTS invoices_delete_manager ON public.invoices;
CREATE POLICY invoices_delete_owner_admin
ON public.invoices FOR DELETE TO authenticated
USING (
  EXISTS (SELECT 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = invoices.business_id)
  AND public.current_business_role(invoices.business_id) = ANY (ARRAY['owner','admin']::text[])
);

-- Invoice item writes are not exposed directly to browser clients. The
-- postgres-owned create_invoice RPC inserts them atomically; owner/admin can
-- correct existing items through the database-authorized path.
DROP POLICY IF EXISTS invoice_items_manage_business ON public.invoice_items;
CREATE POLICY invoice_items_manage_owner_admin
ON public.invoice_items FOR ALL TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.invoices i
    WHERE i.id = invoice_items.invoice_id
      AND public.current_business_role(i.business_id) = ANY (ARRAY['owner','admin']::text[])
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.invoices i
    WHERE i.id = invoice_items.invoice_id
      AND public.current_business_role(i.business_id) = ANY (ARRAY['owner','admin']::text[])
  )
);

-- Add a distinct deal-aware RPC to avoid PostgREST overload ambiguity. The
-- legacy create_invoice signature becomes a guarded compatibility wrapper.

CREATE FUNCTION public.create_invoice_with_deal(
  p_client_name text,
  p_items jsonb,
  p_vat_rate numeric DEFAULT 0,
  p_apply_wht boolean DEFAULT false,
  p_wht_rate numeric DEFAULT 0.05,
  p_client_email text DEFAULT NULL,
  p_client_address text DEFAULT NULL,
  p_job_reference text DEFAULT NULL,
  p_invoice_number text DEFAULT NULL,
  p_due_date timestamptz DEFAULT NULL,
  p_is_proforma boolean DEFAULT false,
  p_notes text DEFAULT NULL,
  p_currency text DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL,
  p_business_id uuid DEFAULT NULL,
  p_deal_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff record;
  v_bid uuid;
  v_item jsonb;
  v_subtotal numeric(12,2) := 0;
  v_vat_amount numeric(12,2) := 0;
  v_wht_amount numeric(12,2) := 0;
  v_total numeric(12,2) := 0;
  v_invoice_id uuid;
  v_invoice_number text;
  v_qty integer;
  v_unit_price numeric(12,2);
  v_line_total numeric(12,2);
  v_client_name text;
  v_client_email text;
  v_job_reference text;
  v_deal_business_id uuid;
  v_deal_contact_id uuid;
  v_deal_title text;
  v_deal_contact_name text;
  v_deal_contact_email text;
  v_effective_role text;
BEGIN
  SELECT *
    INTO v_staff
  FROM public.get_current_staff() gcs
  WHERE p_business_id IS NULL OR gcs.business_id = p_business_id
  LIMIT 1;

  IF NOT FOUND OR v_staff.business_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := COALESCE(p_business_id, v_staff.business_id);
  IF v_bid IS DISTINCT FROM v_staff.business_id THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  PERFORM public.assert_business_access(v_bid);

  v_effective_role := public.current_business_role(v_bid);
  IF v_effective_role IS NULL OR v_effective_role NOT IN ('owner', 'admin', 'manager') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  -- Enforce module entitlement server-side; the route guard is not a security
  -- boundary. Finance is Starter-tier in the current production plan matrix.
  IF NOT EXISTS (
    SELECT 1
    FROM public.can_access_module(v_bid, 'finance') AS module_access
    WHERE module_access.can_access = true
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'MODULE_NOT_ENTITLED', 'module', 'finance');
  END IF;

  IF p_staff_id IS NOT NULL
     AND p_staff_id IS DISTINCT FROM v_staff.id
     AND NOT EXISTS (
       SELECT 1 FROM public.staff s
       WHERE s.id = p_staff_id AND s.business_id = v_bid
     ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'STAFF_NOT_IN_BUSINESS');
  END IF;

  IF p_deal_id IS NOT NULL THEN
    SELECT
      d.business_id,
      d.contact_id,
      d.title,
      COALESCE(NULLIF(d.contact_name, ''), NULLIF(c.full_name, ''), c.name),
      c.email
    INTO
      v_deal_business_id,
      v_deal_contact_id,
      v_deal_title,
      v_deal_contact_name,
      v_deal_contact_email
    FROM public.deals d
    LEFT JOIN public.contacts c
      ON c.id = d.contact_id AND c.business_id = d.business_id
    WHERE d.id = p_deal_id;

    IF NOT FOUND OR v_deal_business_id IS DISTINCT FROM v_bid THEN
      RETURN jsonb_build_object('ok', false, 'error', 'DEAL_NOT_IN_BUSINESS');
    END IF;

    IF v_deal_contact_id IS NOT NULL
       AND NOT EXISTS (
         SELECT 1 FROM public.contacts c
         WHERE c.id = v_deal_contact_id AND c.business_id = v_bid
       ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'DEAL_CONTACT_NOT_IN_BUSINESS');
    END IF;
  END IF;

  v_client_name := COALESCE(NULLIF(btrim(p_client_name), ''), v_deal_contact_name);
  v_client_email := COALESCE(NULLIF(btrim(p_client_email), ''), v_deal_contact_email);
  v_job_reference := COALESCE(NULLIF(btrim(p_job_reference), ''), v_deal_title);

  IF COALESCE(v_client_name, '') = '' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'CLIENT_REQUIRED');
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ITEMS_REQUIRED');
  END IF;
  IF jsonb_array_length(p_items) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ITEMS_REQUIRED');
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::integer, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    IF v_qty <= 0 OR v_unit_price < 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVALID_LINE_ITEM');
    END IF;
    v_line_total := v_qty * v_unit_price;
    v_subtotal := v_subtotal + v_line_total;
  END LOOP;

  v_vat_amount := ROUND(v_subtotal * COALESCE(p_vat_rate, 0), 2);
  v_wht_amount := CASE
    WHEN p_apply_wht THEN ROUND(v_subtotal * COALESCE(p_wht_rate, 0), 2)
    ELSE 0
  END;
  v_total := v_subtotal + v_vat_amount;

  IF v_total < 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_TOTAL');
  END IF;

  v_invoice_number := COALESCE(p_invoice_number, 'INV-' || to_char(NOW(), 'YYMMDDHHMISS'));

  INSERT INTO public.invoices (
    business_id, deal_id, invoice_number, client_name, client_email, client_address,
    job_reference, subtotal, vat_rate, vat_amount, wht_rate, wht_amount, total,
    amount_paid, balance, status, issue_date, due_date, is_proforma, notes,
    currency, staff_id
  )
  VALUES (
    v_bid, p_deal_id, v_invoice_number, v_client_name, v_client_email, p_client_address,
    v_job_reference, v_subtotal, COALESCE(p_vat_rate, 0), v_vat_amount,
    CASE WHEN p_apply_wht THEN COALESCE(p_wht_rate, 0) ELSE 0 END, v_wht_amount,
    v_total, 0, v_total, 'draft', CURRENT_DATE, p_due_date, p_is_proforma, p_notes,
    p_currency, COALESCE(p_staff_id, v_staff.id)
  )
  RETURNING id INTO v_invoice_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::integer, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    v_line_total := v_qty * v_unit_price;
    INSERT INTO public.invoice_items(invoice_id, description, quantity, unit_price, total)
    VALUES (v_invoice_id, v_item->>'description', v_qty, v_unit_price, v_line_total);
  END LOOP;

  RETURN jsonb_build_object(
    'ok', true,
    'invoice_id', v_invoice_id,
    'invoice_number', v_invoice_number,
    'deal_id', p_deal_id,
    'subtotal', v_subtotal,
    'vat_amount', v_vat_amount,
    'wht_amount', v_wht_amount,
    'total', v_total,
    'balance', v_total
  );
EXCEPTION
  WHEN SQLSTATE '42501' THEN RAISE;
  WHEN OTHERS THEN
    RAISE NOTICE 'create_invoice failed: %', SQLERRM;
    RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_CREATE_FAILED');
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_invoice(
  p_client_name text,
  p_items jsonb,
  p_vat_rate numeric DEFAULT 0,
  p_apply_wht boolean DEFAULT false,
  p_wht_rate numeric DEFAULT 0.05,
  p_client_email text DEFAULT NULL,
  p_client_address text DEFAULT NULL,
  p_job_reference text DEFAULT NULL,
  p_invoice_number text DEFAULT NULL,
  p_due_date timestamptz DEFAULT NULL,
  p_is_proforma boolean DEFAULT false,
  p_notes text DEFAULT NULL,
  p_currency text DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT public.create_invoice_with_deal(
    p_client_name, p_items, p_vat_rate, p_apply_wht, p_wht_rate,
    p_client_email, p_client_address, p_job_reference, p_invoice_number,
    p_due_date, p_is_proforma, p_notes, p_currency, p_staff_id,
    p_business_id, NULL::uuid
  );
$function$;

REVOKE ALL ON FUNCTION public.create_invoice(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invoice(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid
) TO authenticated;

REVOKE ALL ON FUNCTION public.create_invoice_with_deal(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid, uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invoice_with_deal(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid, uuid
) TO authenticated;

NOTIFY pgrst, 'reload schema';
