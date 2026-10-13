-- Fail closed for currency conversion when no effective positive rate exists.
-- The previous RPC used COALESCE(rate, 1), and the browser helper repeated that
-- fallback. With an empty exchange_rates table this silently treated every
-- distinct currency pair as 1:1, corrupting displayed amounts.
--
-- Keep legacy NULL rates during drift repair: imposing NOT NULL here could
-- abort the migration before the safe RPCs are installed. The conversion RPC
-- below ignores NULL/nonpositive rates; the editor rejects new invalid values.
ALTER TABLE public.exchange_rates
  DROP CONSTRAINT IF EXISTS exchange_rates_rate_positive_check;
ALTER TABLE public.exchange_rates
  ADD CONSTRAINT exchange_rates_rate_positive_check
  CHECK (rate IS NULL OR rate > 0);

CREATE OR REPLACE FUNCTION public.get_exchange_rate(
  p_from_currency text,
  p_to_currency text
)
RETURNS numeric
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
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

  -- No fabricated 1:1 conversion when the pair is missing or inactive.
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
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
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

-- Migration-time regression: missing rates must never become a 1:1 conversion.
DO $verify$
BEGIN
  IF public.get_exchange_rate('__NO_RATE_FROM__', '__NO_RATE_TO__') IS NOT NULL THEN
    RAISE EXCEPTION 'missing exchange rate must return NULL';
  END IF;
  IF public.convert_currency(100, '__NO_RATE_FROM__', '__NO_RATE_TO__') IS NOT NULL THEN
    RAISE EXCEPTION 'missing exchange rate must not fabricate a converted amount';
  END IF;
  IF public.get_exchange_rate('USD', 'USD') IS DISTINCT FROM 1::numeric THEN
    RAISE EXCEPTION 'same-currency exchange rate must equal one';
  END IF;
  IF public.convert_currency(100, 'USD', 'USD') IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'same-currency conversion must preserve the amount';
  END IF;
END
$verify$;
