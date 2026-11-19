-- Create invoices with an optional, verified CRM contact identity.
-- The existing create_invoice signature remains available for legacy callers.
-- This wrapper validates the contact against the caller's business, calls the
-- canonical server-derived invoice RPC, and links the contact in the same
-- transaction. A failure rolls back invoice creation and line items.

CREATE OR REPLACE FUNCTION public.create_invoice_for_contact(
  p_client_name text,
  p_items jsonb,
  p_vat_rate numeric,
  p_apply_wht boolean,
  p_wht_rate numeric,
  p_client_email text,
  p_client_address text,
  p_job_reference text,
  p_invoice_number text,
  p_due_date timestamptz,
  p_is_proforma boolean,
  p_notes text,
  p_currency text,
  p_staff_id uuid,
  p_business_id uuid,
  p_contact_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $create_invoice_for_contact$
DECLARE
  v_staff record;
  v_result jsonb;
  v_invoice_id uuid;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff();
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_staff.business_id THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  IF p_contact_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.contacts c
    WHERE c.id = p_contact_id AND c.business_id = v_staff.business_id
  ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'CONTACT_NOT_FOUND');
  END IF;

-- The authenticated staff identity is server-derived. Do not trust the
  -- caller-supplied p_staff_id for invoice attribution.
    v_result := public.create_invoice(
    p_client_name, p_items, p_vat_rate, p_apply_wht, p_wht_rate,
    p_client_email, p_client_address, p_job_reference, p_invoice_number,
    p_due_date, p_is_proforma, p_notes, p_currency, v_staff.id,
    v_staff.business_id
  );

  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RETURN v_result;
  END IF;

  IF p_contact_id IS NOT NULL THEN
    v_invoice_id := (v_result->>'invoice_id')::uuid;
    UPDATE public.invoices
    SET contact_id = p_contact_id
    WHERE id = v_invoice_id AND business_id = v_staff.business_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Invoice contact link could not be saved.';
    END IF;
  END IF;

  RETURN v_result;
END;
$create_invoice_for_contact$;

REVOKE ALL ON FUNCTION public.create_invoice_for_contact(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid, uuid
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_invoice_for_contact(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid, uuid
) TO authenticated;

COMMENT ON FUNCTION public.create_invoice_for_contact(
  text, jsonb, numeric, boolean, numeric, text, text, text, text,
  timestamptz, boolean, text, text, uuid, uuid, uuid
) IS
  'Creates an invoice through the canonical server-derived RPC and optionally links a CRM contact from the caller business in the same transaction.';
