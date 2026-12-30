-- Final-order ACL and search-path closure for the legacy authenticated
-- currency helpers. Earlier migrations granted authenticated but left the
-- PostgreSQL default PUBLIC EXECUTE privilege intact.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_exchange_rate(
  p_from_currency text,
  p_to_currency text
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_rate numeric;
  v_from text := upper(nullif(btrim(p_from_currency), ''));
  v_to text := upper(nullif(btrim(p_to_currency), ''));
BEGIN
  IF v_from IS NULL OR v_to IS NULL THEN
    RETURN NULL;
  END IF;
  IF v_from = v_to THEN
    RETURN 1;
  END IF;

  SELECT er.rate
    INTO v_rate
  FROM public.exchange_rates AS er
  WHERE upper(er.base_currency) = v_from
    AND upper(er.target_currency) = v_to
    AND er.rate > 0
    AND er.effective_from <= CURRENT_DATE
    AND (er.effective_to IS NULL OR er.effective_to >= CURRENT_DATE)
  ORDER BY er.effective_from DESC, er.created_at DESC
  LIMIT 1;

  RETURN v_rate;
END;
$function$;

CREATE OR REPLACE FUNCTION public.convert_currency(
  p_amount numeric,
  p_from_currency text,
  p_to_currency text
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_rate numeric;
BEGIN
  IF p_amount IS NULL THEN
    RETURN NULL;
  END IF;
  IF upper(nullif(btrim(p_from_currency), '')) IS NULL
     OR upper(nullif(btrim(p_to_currency), '')) IS NULL THEN
    RETURN NULL;
  END IF;
  IF upper(btrim(p_from_currency)) = upper(btrim(p_to_currency)) THEN
    RETURN p_amount;
  END IF;

  v_rate := public.get_exchange_rate(p_from_currency, p_to_currency);
  IF v_rate IS NULL OR v_rate <= 0 THEN
    RETURN NULL;
  END IF;
  RETURN p_amount * v_rate;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_exchange_rate(text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_currency(numeric, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_exchange_rate(text, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.convert_currency(numeric, text, text) TO authenticated, service_role;

COMMENT ON FUNCTION public.get_exchange_rate(text, text) IS
  'Authenticated currency helper. Empty search_path; no PUBLIC or anon EXECUTE; service_role retains execution.';
COMMENT ON FUNCTION public.convert_currency(numeric, text, text) IS
  'Authenticated currency helper. Empty search_path; no PUBLIC or anon EXECUTE; service_role retains execution.';

COMMIT;
