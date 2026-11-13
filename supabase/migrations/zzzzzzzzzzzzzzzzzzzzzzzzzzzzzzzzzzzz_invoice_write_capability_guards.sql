-- Enforce invoice create/payment capabilities at the database write boundary.
-- SECURITY DEFINER RPCs retain the caller's auth.uid(), so these triggers
-- protect direct table writes and privileged RPC writes alike. Trusted service
-- role settlement from verified payment providers remains available.
CREATE OR REPLACE FUNCTION public.enforce_invoice_write_capabilities()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_role text;
  v_staff_id uuid;
  v_invoice_business_id uuid;
BEGIN
  IF auth.role() = 'service_role' THEN
    RETURN NEW;
  END IF;

  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF TG_TABLE_NAME = 'invoices' AND TG_OP = 'INSERT' THEN
    SELECT s.role, s.id
      INTO v_role, v_staff_id
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 WHEN 'manager' THEN 3
       WHEN 'team_lead' THEN 2 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'INVOICE_CREATE_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    IF NEW.staff_id IS NOT NULL
       AND NEW.staff_id IS DISTINCT FROM v_staff_id
       AND v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_STAFF_DELEGATION_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'invoices' AND TG_OP = 'UPDATE'
     AND NEW.amount_paid IS DISTINCT FROM OLD.amount_paid THEN
    SELECT s.role
      INTO v_role
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'payments' AND TG_OP = 'INSERT'
     AND NEW.invoice_id IS NOT NULL THEN
    SELECT i.business_id INTO v_invoice_business_id
      FROM public.invoices AS i
     WHERE i.id = NEW.invoice_id;

    IF v_invoice_business_id IS NULL
       OR v_invoice_business_id IS DISTINCT FROM NEW.business_id THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_TENANT_MISMATCH' USING ERRCODE = '42501';
    END IF;

    SELECT s.role
      INTO v_role
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_invoice_write_capabilities() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS enforce_invoice_create_capability ON public.invoices;
CREATE TRIGGER enforce_invoice_create_capability
BEFORE INSERT ON public.invoices
FOR EACH ROW EXECUTE FUNCTION public.enforce_invoice_write_capabilities();

DROP TRIGGER IF EXISTS enforce_invoice_payment_capability ON public.invoices;
CREATE TRIGGER enforce_invoice_payment_capability
BEFORE UPDATE OF amount_paid ON public.invoices
FOR EACH ROW
WHEN (NEW.amount_paid IS DISTINCT FROM OLD.amount_paid)
EXECUTE FUNCTION public.enforce_invoice_write_capabilities();

DROP TRIGGER IF EXISTS enforce_invoice_payment_record_capability ON public.payments;
CREATE TRIGGER enforce_invoice_payment_record_capability
BEFORE INSERT ON public.payments
FOR EACH ROW
WHEN (NEW.invoice_id IS NOT NULL)
EXECUTE FUNCTION public.enforce_invoice_write_capabilities();
